"""Verify private photo uploads on disposable real Supabase Storage and GoTrue services."""

import argparse
import base64
import hashlib
import hmac
import json
import os
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path
from tempfile import TemporaryDirectory

import auth_mail_smoke as smoke


STORAGE = "http://127.0.0.1:55437"
STORAGE_IMAGE = "public.ecr.aws/supabase/storage-api:v1.106.5"
ISSUER = "shubhmangal-photo-worker-fixture"
smoke.AUTH = "http://127.0.0.1:55441"
smoke.MAIL = "http://127.0.0.1:55444"
smoke.CALLBACK = "http://127.0.0.1:55445/auth/callback"
smoke.REST = "http://127.0.0.1:55446"


def published_port(origin, container_port):
    return f"{urllib.parse.urlsplit(origin).port}:{container_port}"


def token(secret, role):
    def encode(raw):
        return base64.urlsafe_b64encode(raw).decode().rstrip("=")

    header = encode(b'{"alg":"HS256","typ":"JWT"}')
    claims = encode(json.dumps({"role": role, "iss": ISSUER, "exp": int(time.time()) + 3600}).encode())
    message = f"{header}.{claims}"
    return message + "." + encode(hmac.new(secret.encode(), message.encode(), hashlib.sha256).digest())


def start_container(name, network, image, env=None, port=None):
    settings = env or {}
    publish = ("-p", f"127.0.0.1:{port}") if port else ()
    smoke.check(smoke.docker("run", "-d", "--pull=never", "--name", name, "--network", network, *publish,
                            *(value for key in settings for value in ("-e", key)), image,
                            environment={**os.environ, **settings}, check_result=False),
                "Could not start " + name.rsplit("-", 1)[-1] + " container")


def storage_request(path, access, data=None, method=None, mime="image/jpeg"):
    req = urllib.request.Request(STORAGE + path, data=data, method=method, headers={
        "Authorization": "Bearer " + access,
        "Content-Type": mime,
        "x-upsert": "false",
    })
    try:
        with smoke.opener.open(req, timeout=10) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        with error:
            return error.code, error.read()


def member():
    credentials = {"email": "photo-" + secrets.token_hex(5) + "@example.test", "password": secrets.token_urlsafe(24)}
    redirect = "?" + urllib.parse.urlencode({"redirect_to": smoke.CALLBACK})
    smoke.check(smoke.request(smoke.AUTH, "/signup" + redirect, credentials)[0] == 200, "Photo fixture signup failed")
    smoke.verify(smoke.mail_link(credentials["email"]))
    return smoke.response_json(smoke.AUTH, "/token?grant_type=password", credentials, None, "Photo fixture sign-in failed")


def worker_environment(service):
    return {**os.environ, "PHOTO_WORKER_REST_URL": smoke.REST, "PHOTO_WORKER_STORAGE_URL": STORAGE,
            "PHOTO_WORKER_SERVICE_TOKEN": service}


def member_rpc(access, name, params):
    return smoke.response_json(smoke.REST, "/rpc/" + name, params, access, name + " failed")


def upgrade_totp(access):
    factor = smoke.response_json(smoke.AUTH, "/factors", {"factor_type": "totp", "friendly_name": "Isolated reviewer"},
                                 access, "Staff TOTP enrollment failed")
    path = "/factors/" + str(uuid.UUID(factor["id"]))
    challenge = smoke.response_json(smoke.AUTH, path + "/challenge", {}, access, "Staff TOTP challenge failed")
    if int(time.time()) % 30 >= 28:
        time.sleep(2)
    secret = factor["totp"]["secret"]
    key = base64.b32decode(secret.upper() + "=" * (-len(secret) % 8))
    digest = hmac.digest(key, (int(time.time()) // 30).to_bytes(8, "big"), "sha1")
    index = digest[-1] & 15
    code = (int.from_bytes(digest[index:index + 4], "big") & 0x7fffffff) % 1_000_000
    upgraded = smoke.response_json(smoke.AUTH, path + "/verify", {"challenge_id": challenge["id"], "code": f"{code:06d}"},
                                    access, "Staff TOTP verification failed")["access_token"]
    smoke.check({"password", "totp"} <= smoke.methods(upgraded), "GoTrue did not attest password and TOTP methods")
    return upgraded


def review_and_publish(database, owner, another, profile, photo, normalized_path):
    catalog = member_rpc(owner, "sm_member_onboarding_catalog", {"p_city_query": "Fixture"})
    version = member_rpc(owner, "sm_save_member_onboarding_basics", {"p_profile": profile, "p_version": 1,
        "p_gender": "female", "p_marital": "never_married", "p_language": catalog["languages"][0]["id"],
        "p_city": catalog["cities"][0]["id"], "p_height": None})
    details = member_rpc(owner, "sm_member_submission", {"p_profile": profile})
    for policy in details["policies"]:
        status, _, _ = smoke.request(smoke.REST, "/rpc/sm_accept_member_policy",
                                     {"p_profile": profile, "p_policy": policy["policy_id"]}, owner)
        smoke.check(status in (200, 204), "Member could not accept the current fixture policy")
    declaration = member_rpc(owner, "sm_member_community_declaration", {"p_profile": profile})
    member_rpc(owner, "sm_record_member_community_declaration", {"p_profile": profile,
               "p_declaration_version": declaration["declaration_version"], "p_declared": True})
    member_rpc(owner, "sm_submit_member_profile", {"p_profile": profile, "p_version": version})

    reviewer = member()
    account = uuid.UUID(reviewer["user"]["id"])
    smoke.sql(database, command=f"""
        INSERT INTO security.permissions (code) VALUES ('profile_review');
        INSERT INTO security.role_permissions (role_id, permission_id)
        SELECT r.id, p.id FROM security.roles AS r CROSS JOIN security.permissions AS p
        WHERE r.code = 'verifier' AND p.code = 'profile_review';
        INSERT INTO security.role_assignments (account_id, role_id)
        SELECT '{account}'::uuid, id FROM security.roles WHERE code = 'verifier';
    """)
    password_session = reviewer["access_token"]
    status, _, _ = smoke.request(smoke.REST, "/rpc/sm_claim_staff_profile_review", {}, password_session)
    smoke.check(status in (401, 403), f"Password-only reviewer claim returned HTTP {status}")
    staff = upgrade_totp(password_session)
    assignment = member_rpc(staff, "sm_claim_staff_profile_review", {})
    smoke.check(assignment["profile_id"] == profile and assignment["profile_status"] == "under_review",
                "TOTP reviewer did not claim the actual member submission")
    review = assignment["review_id"]
    visible = {item["photo_id"]: item for item in member_rpc(staff, "sm_staff_review_photos", {"p_review": review})}
    smoke.check(visible[photo]["status"] == "pending", "Reviewer could not list the normalized photo")
    status, _ = storage_request(normalized_path, password_session)
    smoke.check(status in (400, 401, 403, 404), f"Password-only reviewer photo read returned HTTP {status}")
    status, bytes_read = storage_request(normalized_path, staff)
    smoke.check(status == 200 and bytes_read.startswith(b"\xff\xd8"), "Assigned TOTP reviewer could not read normalized JPEG")
    moderated = member_rpc(staff, "sm_moderate_staff_review_photo", {"p_review": review, "p_photo": photo, "p_decision": "approve"})
    smoke.check(moderated["status"] == "approved", "Assigned TOTP reviewer could not approve the photo")
    decision = member_rpc(staff, "sm_decide_staff_profile_review", {"p_review": review,
        "p_version": assignment["profile_version"], "p_decision": "approve", "p_reason": None})
    outcome = member_rpc(owner, "sm_member_review_outcome", {"p_profile": profile})
    smoke.check(decision["profile_status"] == "active" and outcome["profile_status"] == "active",
                "Staff approval did not activate the member profile")
    status, _ = storage_request(normalized_path, staff)
    smoke.check(status in (400, 401, 403, 404), f"Closed reviewer assignment retained photo access (HTTP {status})")
    print("Real GoTrue TOTP reviewer accessed an assigned photo, moderated it, activated the member, and lost photo access after closure.", flush=True)

    query = {"p_profile": profile, "p_after": None, "p_limit": 1, "p_city": None}
    discovered = member_rpc(owner, "sm_member_discover", query)
    smoke.check(discovered == {"profiles": [], "next_cursor": None},
                "Activated member did not receive a valid empty discovery page")
    status, body, _ = smoke.request(smoke.REST, "/rpc/sm_member_discover", query, another)
    smoke.check(status == 403 and json.loads(body).get("code") == "42501",
                f"Foreign member discovery returned HTTP {status}")
    print("PostgREST returned a valid empty discovery page to the activated member and denied a foreign member.", flush=True)


def exercise(database, service, worker=None):
    owner = member()["access_token"]
    another = member()["access_token"]
    draft = {"p_profile": None, "p_version": None, "p_display_name": "Synthetic photo member",
             "p_birth_date": "1990-01-01", "p_about": None}
    profile = smoke.response_json(smoke.REST, "/rpc/sm_save_member_draft", draft, owner, "Photo draft creation failed")
    reservation = smoke.response_json(smoke.REST, "/rpc/sm_reserve_member_photo",
                                     {"p_profile": profile, "p_slot": 1, "p_request": str(uuid.uuid4())},
                                     owner, "Photo reservation failed")
    path = "/object/profile-media/" + reservation["upload_path"]
    payload = b"Synthetic bytes with deliberately incorrect JPEG declaration"
    status, _ = storage_request(path, another, payload, "POST")
    smoke.check(status in (400, 401, 403), f"Unowned upload returned HTTP {status}")
    status, _ = storage_request(path.replace("/object/", "/object/upload/sign/"), owner, b"{}", "POST", "application/json")
    smoke.check(status in (400, 401, 403), f"Signed upload authorization returned HTTP {status}")
    status, _ = storage_request(path, owner, payload, "POST", "image/png")
    smoke.check(status in (400, 401, 403, 415), f"Wrong media type returned HTTP {status}")
    status, body = storage_request(path, owner, payload, "POST")
    if status not in (200, 201):
        code = json.loads(body).get("code")
        known = {"AccessDenied", "InvalidRequest", "NoSuchBucket", "InternalError", "InvalidMimeType"}
        raise RuntimeError(f"Reserved JPEG upload returned HTTP {status}, {code if code in known else 'unclassified'}")
    status, _ = storage_request(path.replace("/object/", "/object/authenticated/"), owner)
    smoke.check(status in (400, 401, 403, 404), f"Owner raw-photo download returned HTTP {status}")
    status, _ = storage_request(path.replace("/object/", "/object/authenticated/"), service)
    smoke.check(status == 200, f"Trusted raw-photo retrieval returned HTTP {status}")
    finalized = smoke.response_json(smoke.REST, "/rpc/sm_finalize_member_photo", {"p_photo": reservation["photo_id"]},
                                    owner, "Storage metadata finalization failed")
    smoke.check(finalized["status"] == "processing", "Unvalidated raw object did not remain in processing")
    if worker:
        source_folder = worker.parent
        with TemporaryDirectory(prefix="shubhmangal-photo-jpeg-") as classes:
            subprocess.run(["javac", "-d", classes, str(source_folder / "NormalizePhoto.java"),
                            str(source_folder / "NormalizePhotoTest.java")], check=True, timeout=30)
            jpeg = subprocess.run(["java", "-Djava.awt.headless=true", "-cp", classes, "NormalizePhotoTest", "--fixture"],
                                  check=True, timeout=15, capture_output=True).stdout
        valid = smoke.response_json(smoke.REST, "/rpc/sm_reserve_member_photo",
                                    {"p_profile": profile, "p_slot": 0, "p_request": str(uuid.uuid4())},
                                    owner, "Second photo reservation failed")
        source_path = "/object/profile-media/" + valid["upload_path"]
        status, _ = storage_request(source_path, owner, jpeg, "POST")
        smoke.check(status in (200, 201), f"Real synthetic JPEG upload returned HTTP {status}")
        smoke.response_json(smoke.REST, "/rpc/sm_finalize_member_photo", {"p_photo": valid["photo_id"]}, owner, "Valid JPEG finalization failed")
        subprocess.run([sys.executable, "-B", str(worker)], check=True, timeout=120, env=worker_environment(service))
        photos = {item["photo_id"]: item for item in member_rpc(owner, "sm_member_photos", {"p_profile": profile})}
        rejected, ready = photos[reservation["photo_id"]], photos[valid["photo_id"]]
        smoke.check(rejected["status"] == "rejected" and rejected["download_path"] is None,
                    "Trusted worker did not reject the bogus JPEG")
        smoke.check(ready["status"] == "pending" and ready["download_path"], "Trusted worker did not register the normalized JPEG")
        normalized_path = "/object/authenticated/profile-media/" + ready["download_path"]
        status, normalized = storage_request(normalized_path, owner)
        smoke.check(status == 200 and normalized.startswith(b"\xff\xd8") and normalized != jpeg,
                    "Owner could not retrieve the trusted JPEG bytes")
        status, _ = storage_request(normalized_path, another)
        smoke.check(status in (400, 401, 403, 404), f"Another member's normalized photo read returned HTTP {status}")
        sign = normalized_path.replace("/object/authenticated/", "/object/sign/")
        status, _ = storage_request(sign, owner, b'{"expiresIn":300}', "POST", "application/json")
        smoke.check(status in (400, 401, 403, 404), f"Owner signed download returned HTTP {status}")
        for raw in (path, source_path):
            status, _ = storage_request(raw.replace("/object/", "/object/authenticated/"), service)
            smoke.check(status in (400, 404), f"Worker left a raw JPEG in Storage (HTTP {status})")
        review_and_publish(database, owner, another, profile, valid["photo_id"], normalized_path)
    print("Real Supabase Storage rejected unowned, signed and wrong-type uploads and returned only authorized raw bytes to the fixture worker.", flush=True)


def main(keep, worker):
    images = (*smoke.IMAGES, STORAGE_IMAGE)
    for image in images:
        smoke.check(smoke.docker("image", "inspect", image, check_result=False), "Missing cached image " + image)
    network = "sm-photo-" + secrets.token_hex(5)
    database, mail, auth, rest, storage = (network + suffix for suffix in ("-db", "-mail", "-api", "-rest", "-storage"))
    password = secrets.token_hex(24)
    secret = secrets.token_hex(48)
    service, anon = token(secret, "service_role"), token(secret, "anon")
    dsn = f"postgres://postgres:{password}@{database}:5432/{smoke.DB_NAME}"
    watch = None
    smoke.docker("network", "create", network)
    try:
        start_container(database, network, images[0], {"POSTGRES_PASSWORD": password, "POSTGRES_DB": smoke.DB_NAME})
        smoke.wait_for(lambda: smoke.docker("exec", database, "pg_isready", "-h", "127.0.0.1", "-U", "postgres",
                                            check_result=False), "Disposable PostgreSQL did not start")
        smoke.sql(database, command=f"CREATE SCHEMA auth; ALTER ROLE postgres IN DATABASE {smoke.DB_NAME} SET search_path = auth, public")
        smoke.sql(database, command="""
            CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE SET search_path TO ''
            AS $$ SELECT (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid $$;
        """)
        start_container(storage, network, STORAGE_IMAGE, {"ANON_KEY": anon, "SERVICE_KEY": service,
            "AUTH_JWT_SECRET": secret, "DATABASE_URL": dsn, "DB_INSTALL_ROLES": "true", "DB_SUPER_USER": "postgres",
            "STORAGE_BACKEND": "file", "FILE_STORAGE_BACKEND_PATH": "/tmp/sm-photo-objects", "FILE_SIZE_LIMIT": "2097152",
            "GLOBAL_S3_BUCKET": "sm-photo-fixture", "TENANT_ID": "fixture", "REGION": "local", "PORT": "5000",
            "DISABLE_EVENTS": "true", "ENABLE_IMAGE_TRANSFORMATION": "false",
        }, published_port(STORAGE, 5000))
        smoke.wait_for(lambda: smoke.request(STORAGE, "/bucket", bearer=service)[0] == 200, "Disposable Storage did not start")
        smoke.sql(database, command="""
            DO $$ BEGIN IF to_regprocedure('storage.allow_only_operation(text)') IS NULL THEN
                RAISE EXCEPTION 'Storage missing operation-specific access helper'; END IF; END $$;
            ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated;
            ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon, authenticated;
            ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT EXECUTE ON FUNCTIONS TO anon, authenticated;
            GRANT USAGE ON SCHEMA auth TO anon, authenticated;
        """)
        smoke.docker("exec", "-i", database, "psql", "-Xqw", "-v", "ON_ERROR_STOP=1", "-U", "postgres", "-d", smoke.DB_NAME,
                     input_text="\\getenv local_password POSTGRES_PASSWORD\nALTER ROLE authenticator PASSWORD :'local_password';\n"
                                "REVOKE postgres FROM authenticator;\nGRANT anon, authenticated, service_role TO authenticator;\n")
        start_container(mail, network, images[1], port=published_port(smoke.MAIL, 8025))
        start_container(auth, network, images[2], {"GOTRUE_DB_DATABASE_URL": dsn, "GOTRUE_JWT_SECRET": secret,
            "GOTRUE_API_HOST": "0.0.0.0", "GOTRUE_API_PORT": "9999", "API_EXTERNAL_URL": smoke.AUTH,
            "GOTRUE_SITE_URL": smoke.CALLBACK, "GOTRUE_URI_ALLOW_LIST": smoke.CALLBACK, "GOTRUE_DB_DRIVER": "postgres",
            "GOTRUE_DB_NAMESPACE": "auth", "GOTRUE_JWT_EXP": "3600", "GOTRUE_JWT_AUD": "authenticated",
            "GOTRUE_JWT_DEFAULT_GROUP_NAME": "authenticated", "GOTRUE_EXTERNAL_EMAIL_ENABLED": "true",
            "GOTRUE_EXTERNAL_EMAIL_MAGIC_LINK_ENABLED": "false",
            "GOTRUE_MAILER_AUTOCONFIRM": "false", "GOTRUE_MAILER_URLPATHS_CONFIRMATION": "/verify",
            "GOTRUE_PASSWORD_MIN_LENGTH": "12", "GOTRUE_SMTP_HOST": mail, "GOTRUE_SMTP_PORT": "1025",
            "GOTRUE_SMTP_ADMIN_EMAIL": "auth@example.test", "GOTRUE_SMTP_MAX_FREQUENCY": "0s",
        }, published_port(smoke.AUTH, 9999))
        smoke.wait_for(lambda: smoke.request(smoke.AUTH, "/health")[0] == 200, "Disposable Auth did not start")
        for name in ("20261216000100_clean_install.sql", "20261216000200_security_hardening.sql",
                     "20261217000100_member_entry.sql", "20261217000200_member_drafts.sql", "20261217000300_member_submission.sql",
                     "20261217000400_staff_review.sql", "20261217000500_private_member_photos.sql",
                     "20261217000700_member_discovery.sql", "20261217000900_member_interests.sql",
                     "20261217001100_member_conversations.sql", "20261217001300_community_declaration.sql"):
            smoke.sql(database, file=smoke.SUPABASE / "candidates" / name)
        if keep or worker:
            smoke.sql(database, file=smoke.SUPABASE / "test-fixtures/member_onboarding.sql")
        smoke.check(smoke.request(STORAGE, "/bucket/profile-media", {"file_size_limit": 2097152, "allowed_mime_types": ["image/jpeg"]},
                                  service, "PUT")[0] == 200, "Could not configure the isolated JPEG-only bucket")
        start_container(rest, network, images[3], {"PGRST_DB_URI": dsn.replace("postgres://postgres:", "postgres://authenticator:"),
            "PGRST_JWT_SECRET": secret, "PGRST_DB_SCHEMAS": "public", "PGRST_DB_ANON_ROLE": "anon",
        }, published_port(smoke.REST, 3000))
        smoke.wait_for(lambda: smoke.request(smoke.REST, "/")[0] == 200, "Disposable PostgREST did not start")
        exercise(database, service, worker)
        if keep:
            if worker:
                watch = subprocess.Popen([sys.executable, "-B", str(worker), "--watch"], env=worker_environment(service))
            print(f"Private photo fixture ready. Storage {STORAGE}, Auth {smoke.AUTH}, Mailpit {smoke.MAIL}, REST {smoke.REST}. "
                  "Stop with Ctrl+C or stdin EOF.", flush=True)
            try:
                sys.stdin.read()
            except KeyboardInterrupt:
                pass
    finally:
        try:
            if watch is not None and watch.poll() is None:
                watch.terminate()
                try:
                    watch.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    watch.kill()
        finally:
            smoke.docker("rm", "-f", "-v", rest, auth, storage, mail, database, check_result=False)
            smoke.docker("network", "rm", network, check_result=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keep", action="store_true", help="keep disposable services alive until Ctrl+C or stdin EOF")
    parser.add_argument("--alternate", action="store_true", help="use alternate loopback ports while the Android fixture is running")
    parser.add_argument("--worker", type=Path, help="run a local trusted photo worker against the fixture")
    args = parser.parse_args()
    if args.alternate:
        STORAGE = "http://127.0.0.1:55457"
        smoke.AUTH = "http://127.0.0.1:55461"
        smoke.MAIL = "http://127.0.0.1:55464"
        smoke.CALLBACK = "http://127.0.0.1:55465/auth/callback"
        smoke.REST = "http://127.0.0.1:55466"
    try:
        main(args.keep, args.worker)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error) if type(error) is RuntimeError else "Isolated Storage fixture failed") from None
