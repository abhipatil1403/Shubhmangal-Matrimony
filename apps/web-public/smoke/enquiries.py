"""Disposable PostgreSQL/PostgREST enquiry checks and optional Chromium verification."""

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import hmac
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import time
from urllib.error import HTTPError
from urllib.request import Request
from uuid import uuid4


ROOT = Path(__file__).resolve().parents[3]
WEB = ROOT / "apps/web-public"
sys.path.insert(0, str(ROOT / "supabase/tests"))
import auth_mail_smoke as fixture


DB_IMAGE, _, _, REST_IMAGE = fixture.IMAGES
REST = "http://127.0.0.1:55876"
SITE = "http://127.0.0.1:4180"
SQL_FILES = ROOT / "supabase/candidates"


def jwt(secret):
    def encode(value):
        return base64.urlsafe_b64encode(value).rstrip(b"=")

    header = encode(b'{"typ":"JWT","alg":"HS256"}')
    payload = encode(json.dumps({"iss": "shubhmangal-public-enquiry-fixture", "role": "service_role",
                                "exp": int(time.time()) + 1800}).encode())
    message = header + b"." + payload
    return (message + b"." + encode(hmac.digest(secret.encode(), message, "sha256"))).decode()


def send(site, path, body=None, *, origin=None):
    headers = {"Content-Type": "application/json"} if body is not None else {}
    if origin:
        headers["Origin"] = origin
    data = json.dumps(body).encode() if body is not None else None
    try:
        with fixture.opener.open(Request(site + path, data=data, headers=headers), timeout=35) as response:
            return response.status, response.read()
    except HTTPError as error:
        with error:
            return error.code, error.read()


def run_gateway_smoke(database, browser):
    identifier = str(uuid4())
    address = "site-smoke@example.test"
    input_data = {"request": identifier, "email": address, "name": "Synthetic website visitor", "topic": "getting_started",
                  "message": "Synthetic enquiry recorded by the local website fixture.", "consent": True, "website": ""}
    endpoint = "/api/enquiries"
    fixture.check(send(SITE, endpoint, input_data, origin="https://example.test")[0] == 403,
                  "Cross-origin enquiry was not denied")
    fixture.check(send(SITE, endpoint, {**input_data, "consent": False}, origin=SITE)[0] == 400,
                  "Enquiry without consent was not denied")
    with ThreadPoolExecutor(max_workers=2) as callers:
        receipts = list(callers.map(lambda _: send(SITE, endpoint, input_data, origin=SITE), range(2)))
    fixture.check(all(status == 200 and json.loads(body) == {"received": True} for status, body in receipts),
                  "Concurrent retries did not receive identical redacted receipts")
    fixture.check(send(REST, "/rpc/sm_submit_public_enquiry", {
        "p_request": identifier, "p_email": address, "p_name": None, "p_topic": "getting_started",
        "p_message": "Synthetic direct request.", "p_consent_version": "public-enquiry-1"})[0] in (401, 403),
        "Anonymous direct intake was not denied")
    fixture.check(send(REST, "/public_enquiries")[0] in (401, 403, 404), "Private enquiry data was exposed")
    fixture.sql(database, command=f"""
        DO $$ BEGIN
            IF (SELECT count(*) FROM operations.public_enquiries e JOIN operations.leads l ON l.id = e.lead_id
                WHERE e.reply_email = '{address}' AND l.source = 'public_website' AND e.consent_version = 'public-enquiry-1') <> 1
                OR (SELECT count(*) FROM operations.leads WHERE source = 'public_website') <> 1
                THEN RAISE EXCEPTION 'Gateway did not write one CRM lead with consent'; END IF;
        END $$;
    """)
    print("Actual loopback website gateway and PostgREST passed concurrent persistence, consent, redacted receipt and anonymous denial.", flush=True)
    if browser:
        browser_environment = {key: value for key, value in os.environ.items() if key != "PUBLIC_ENQUIRY_FIXTURE_TOKEN"}
        browser_environment["PUBLIC_ENQUIRY_SMOKE_BROWSER"] = browser
        subprocess.run(["node", "smoke/browser.mjs"], cwd=WEB, env=browser_environment, timeout=90, check=True)
        fixture.sql(database, command="""
            DO $$ BEGIN
                IF NOT EXISTS (SELECT 1 FROM operations.public_enquiries e JOIN operations.leads l ON l.id = e.lead_id
                    WHERE e.reply_email = 'site-browser@example.test' AND e.topic = 'privacy' AND l.source = 'public_website')
                    THEN RAISE EXCEPTION 'Chromium enquiry was not persisted'; END IF;
            END $$;
        """)
        print("Verified the Chromium form’s synthetic enquiry persisted in the CRM lead tables.", flush=True)


def main(sql_only, browser):
    for image in (DB_IMAGE,) if sql_only else (DB_IMAGE, REST_IMAGE):
        fixture.check(fixture.docker("image", "inspect", image, check_result=False), "Required disposable image is not cached")
    prefix = "sm-public-enquiry-" + secrets.token_hex(5)
    database, rest = prefix + "-db", prefix + "-rest"
    password = secrets.token_hex(24)
    secret = secrets.token_hex(48)
    environment = {**os.environ, "POSTGRES_PASSWORD": password, "PGRST_JWT_SECRET": secret,
                   "PGRST_DB_URI": f"postgres://authenticator:{password}@{database}:5432/{fixture.DB_NAME}?sslmode=disable"}
    server = None

    fixture.docker("network", "create", prefix)
    try:
        fixture.docker("run", "-d", "--pull=never", "--name", database, "--network", prefix,
                       "-e", "POSTGRES_PASSWORD", "-e", f"POSTGRES_DB={fixture.DB_NAME}", DB_IMAGE, environment=environment)
        fixture.wait_for(lambda: fixture.docker("exec", database, "pg_isready", "-h", "127.0.0.1", "-U", "postgres",
                                                 check_result=False), "Disposable enquiry database did not start")
        fixture.sql(database, file=ROOT / "supabase/test-fixtures/managed_boundary.sql")
        fixture.sql(database, command="CREATE ROLE service_role NOLOGIN BYPASSRLS;")
        fixture.docker("exec", "-i", database, "psql", "-Xqw", "-v", "ON_ERROR_STOP=1", "-U", "postgres", "-d", fixture.DB_NAME,
                       input_text="\\getenv fixture_password POSTGRES_PASSWORD\n"
                                  "CREATE ROLE authenticator LOGIN NOINHERIT PASSWORD :'fixture_password';\n"
                                  "GRANT anon, authenticated, service_role TO authenticator;\n")
        fixture.sql(database, file=SQL_FILES / "20261216000100_clean_install.sql")
        fixture.sql(database, file=SQL_FILES / "20261217000800_public_enquiries.sql")
        fixture.sql(database, file=ROOT / "supabase/tests/public_enquiries.sql")
        print("Disposable PostgreSQL enquiry permissions, validation, persistence, retries and durable address limit passed.", flush=True)
        if sql_only:
            return

        fixture.docker("run", "-d", "--pull=never", "--name", rest, "--network", prefix, "-p", "127.0.0.1:55876:3000",
                       "-e", "PGRST_DB_URI", "-e", "PGRST_JWT_SECRET", "-e", "PGRST_DB_SCHEMAS=public",
                       "-e", "PGRST_DB_ANON_ROLE=anon", REST_IMAGE, environment=environment)
        fixture.wait_for(lambda: send(REST, "/")[0] == 200, "Disposable enquiry PostgREST did not start")
        server = subprocess.Popen(["node", "node_modules/vite/bin/vite.js", "--mode", "enquiry-fixture"], cwd=WEB,
                                  env={**os.environ, "PUBLIC_ENQUIRY_REST_URL": REST, "PUBLIC_ENQUIRY_FIXTURE_TOKEN": jwt(secret)},
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        fixture.wait_for(lambda: server.poll() is None and send(SITE, "/")[0] == 200, "Disposable website gateway did not start")
        run_gateway_smoke(database, browser)
    finally:
        try:
            if server is not None and server.poll() is None:
                server.terminate()
                try:
                    server.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    server.kill()
        finally:
            fixture.docker("rm", "-f", "-v", rest, database, check_result=False)
            fixture.docker("network", "rm", prefix, check_result=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sql-only", action="store_true", help="run SQL tests without starting PostgREST or the website")
    parser.add_argument("--browser", help="path to an installed Chromium-based browser")
    options = parser.parse_args()
    try:
        main(options.sql_only, options.browser)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error) if type(error) is RuntimeError else "Isolated public enquiry smoke failed") from None
