"""Disposable local Auth protocol check and Android emulator fixture."""

import argparse
import base64
import hashlib
import html
import json
import os
import re
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


AUTH = "http://127.0.0.1:55431"
MAIL = "http://127.0.0.1:55434"
CALLBACK = "http://127.0.0.1:55435/auth/callback"
REST = "http://127.0.0.1:55436"
DB_NAME = "shubhmangal_m02_test"
SUPABASE = Path(__file__).resolve().parents[1]
IMAGES = (
    "postgres:17",
    "public.ecr.aws/supabase/mailpit:v1.31.3",
    "public.ecr.aws/supabase/gotrue:v2.199.0",
    "public.ecr.aws/supabase/postgrest:v16.7",
)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())


def request(base, path, body=None, bearer=None, method=None):
    headers = {"Content-Type": "application/json"}
    if bearer:
        headers["Authorization"] = "Bearer " + bearer
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    try:
        with opener.open(req, timeout=5) as response:
            return response.status, response.read(), response.headers
    except urllib.error.HTTPError as error:
        with error:
            return error.code, error.read(), error.headers


def check(condition, step):
    if not condition:
        raise RuntimeError(step)


def wait_for(call, label):
    for _ in range(35):
        try:
            result = call()
            if result:
                return result
        except (OSError, subprocess.CalledProcessError):
            pass
        time.sleep(1)
    raise RuntimeError(label)


def mail_link(recipient, after=0):
    def find():
        status, body, _ = request(MAIL, "/api/v1/messages")
        if status != 200:
            return None
        messages = [m for m in json.loads(body)["messages"] if any(a["Address"] == recipient for a in m["To"])]
        if len(messages) <= after:
            return None
        _, detail, _ = request(MAIL, "/api/v1/message/" + messages[0]["ID"])
        content = json.loads(detail)
        for candidate in re.findall(r'https?://[^\s<>"\']+', html.unescape(content["HTML"] + " " + content["Text"])):
            parsed = urllib.parse.urlsplit(candidate)
            if f"{parsed.scheme}://{parsed.netloc}" == AUTH and parsed.path == "/verify":
                return parsed
        return None

    return wait_for(find, "Expected confirmation or recovery email did not reach local Mailpit")


def verify(link):
    _, _, headers = request(AUTH, link.path + "?" + link.query)
    location = urllib.parse.urlsplit(headers.get("Location", ""))
    check(location._replace(query="", fragment="").geturl() == CALLBACK, "Unexpected email callback destination")
    return urllib.parse.parse_qs(location.query)


def methods(token):
    # This is a fixture assertion over a token returned by local Auth.
    # Application authorisation must use server-verified claims.
    encoded = token.split(".")[1]
    claims = json.loads(base64.urlsafe_b64decode(encoded + "=" * (-len(encoded) % 4)))
    return {entry["method"] for entry in claims["amr"]}


def pkce_proof():
    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    return verifier, {"code_challenge": challenge, "code_challenge_method": "s256"}


def response_json(base, path, body, token, step):
    status, response, _ = request(base, path, body, token)
    if status != 200:
        code = json.loads(response).get("code")
        known = {"40001", "42501", "PGRST301", "PGRST302", "PGRST303", "PGRST202"}
        raise RuntimeError(f"{step} (HTTP {status}, {code if code in known else 'unclassified'})")
    return json.loads(response)


def exercise_submission(token, other_token, recovery_token, profile, version):
    profile_body = {"p_profile": profile}
    summary_path = "/rpc/sm_member_submission"
    for unauthorized in (other_token, recovery_token):
        check(request(REST, summary_path, profile_body, unauthorized)[0] == 403,
              "Onboarding exposed an unauthorized draft")
    initial = response_json(REST, summary_path, profile_body, token, "Read submission prerequisites")
    check(initial["policies_available"] and not initial["basics_complete"], "Invalid draft prerequisites")
    catalog = response_json(REST, "/rpc/sm_member_onboarding_catalog", {"p_city_query": "Fixture"}, token,
                            "Search onboarding catalog")
    check(len(catalog["cities"]) == 1 and catalog["languages"], "Missing bounded catalog match")
    basics = {**profile_body, "p_version": version, "p_gender": "male", "p_marital": "never_married",
              "p_language": catalog["languages"][0]["id"], "p_city": catalog["cities"][0]["id"], "p_height": None}
    next_version = response_json(REST, "/rpc/sm_save_member_onboarding_basics", basics, token, "Save onboarding basics")
    privacy = {**profile_body, "p_version": next_version, "p_discoverable": False, "p_photo_visibility": "approved_requests",
               "p_income_visible": False, "p_family_visible": False, "p_activity_visible": False}
    next_version = response_json(REST, "/rpc/sm_set_member_draft_privacy", privacy, token, "Save draft privacy")
    declaration = response_json(REST, "/rpc/sm_member_community_declaration", profile_body, token, "Read community declaration")
    check(not declaration["declared"], "The synthetic draft already had a community declaration")
    attestation = {**profile_body, "p_declaration_version": declaration["declaration_version"], "p_declared": True}
    check(response_json(REST, "/rpc/sm_record_member_community_declaration", attestation, token,
                        "Record the synthetic member declaration")["declared"], "Declaration did not persist")
    submit_path = "/rpc/sm_submit_member_profile"
    submission = {**profile_body, "p_version": next_version}
    check(request(REST, "/rpc/sm_submit_profile", profile_body, token)[0] in (401, 403, 404),
          "Legacy submit bypass remained callable")
    check(request(REST, submit_path, submission, token)[0] == 400, "Missing consent did not prevent submission")
    for policy in initial["policies"]:
        consent = {**profile_body, "p_policy": policy["policy_id"]}
        check(request(REST, "/rpc/sm_accept_member_policy", consent, token)[0] in (200, 204), "Accept current policy")
    persisted = response_json(REST, summary_path, profile_body, token, "Restore privacy and consent")
    check(persisted["basics_complete"] and all(policy["accepted"] for policy in persisted["policies"])
          and persisted["privacy"]["photo_visibility"] == "approved_requests", "Onboarding edits did not persist")
    check(response_json(REST, submit_path, submission, token, "Submit profile") == next_version + 1,
          "Submit did not advance profile version")
    check(response_json(REST, submit_path, submission, token, "Retry submission") == next_version + 1,
          "Submit retry did not return the original result")
    outcome = response_json(REST, "/rpc/sm_member_review_outcome", {}, token, "Read member review outcome")
    check(outcome["profile_id"] == profile and outcome["profile_status"] == "submitted", "Invalid member review state")
    check(response_json(REST, "/rpc/sm_member_review_outcome", {}, other_token, "Read unrelated member review outcome") is None,
          "Member saw an unrelated review outcome")


def exercise():
    email = "member-" + secrets.token_hex(5) + "@example.test"
    password = secrets.token_urlsafe(24)
    signup = {"email": email, "password": password}
    sign_up_verifier, sign_up_challenge = pkce_proof()
    redirect = "?" + urllib.parse.urlencode({"redirect_to": CALLBACK})
    check(request(AUTH, "/signup" + redirect, {**signup, "password": "short"})[0] >= 400,
          "Short password was accepted")
    status, failure_body, _ = request(AUTH, "/signup" + redirect, {**signup, **sign_up_challenge})
    if status != 200:
        code = json.loads(failure_body).get("error_code")
        known = {"unexpected_failure", "email_address_invalid", "email_address_not_authorized",
                 "over_email_send_rate_limit", "signup_disabled", "weak_password", "validation_failed"}
        raise RuntimeError(f"Signup failed (HTTP {status}, {code if code in known else 'unclassified'})")
    check(request(AUTH, "/token?grant_type=password", signup)[0] in (400, 401, 403),
          "Unconfirmed member received a password session")
    confirmation = mail_link(email)
    codes = verify(confirmation).get("code", [])
    check(len(codes) == 1, "Confirmation callback did not return a PKCE code")
    confirmed = response_json(AUTH, "/token?grant_type=pkce",
                              {"auth_code": codes[0], "code_verifier": sign_up_verifier}, None, "Confirmation PKCE exchange failed")
    check(request(AUTH, "/logout?scope=local", {}, confirmed["access_token"])[0] == 204,
          "Confirmation session was not revoked")
    for path, body in (("/magiclink", {"email": email}), ("/otp", {"email": email, "create_user": False})):
        status, response, _ = request(AUTH, path + redirect, body)
        error = json.loads(response)
        check(status == 422 and error.get("error_code") == "email_provider_disabled",
              f"Passwordless route {path} did not reject via the disabled provider (HTTP {status})")
    status, inbox, _ = request(MAIL, "/api/v1/messages")
    check(status == 200 and sum(any(address["Address"] == email for address in message["To"])
                                for message in json.loads(inbox)["messages"]) == 1,
          "A passwordless request delivered email to the synthetic member")
    status, body, _ = request(AUTH, "/token?grant_type=password", signup)
    check(status == 200, "Confirmed member could not sign in")
    first = json.loads(body)
    check("password" in methods(first["access_token"]), "Password session has no password authentication method")
    anonymous = request(REST, "/rpc/sm_member_entry", {})[0]
    check(anonymous in (401, 403), f"Anonymous member entry returned HTTP {anonymous}")
    member = response_json(REST, "/rpc/sm_member_entry", {}, first["access_token"], "Member entry failed")
    check(len(member) == 1 and member[0]["account_id"] == first["user"]["id"], "Member account was not synchronized")
    draft_list = "/rpc/sm_member_drafts"
    draft_save = "/rpc/sm_save_member_draft"
    draft = {"p_profile": None, "p_version": None, "p_display_name": "Synthetic member",
             "p_birth_date": "1990-01-01", "p_about": "Synthetic introduction"}
    profile = response_json(REST, draft_save, draft, first["access_token"], "Draft profile creation failed")
    status, body, _ = request(AUTH, "/token?grant_type=refresh_token", {"refresh_token": first["refresh_token"]})
    check(status == 200, "Refresh failed")
    rotated = json.loads(body)
    check(rotated["refresh_token"] != first["refresh_token"], "Refresh token did not rotate")
    drafts = response_json(REST, draft_list, {}, rotated["access_token"], "Draft profile restore failed")
    check(drafts == [{"profile_id": profile, "profile_status": "draft", "profile_version": 1,
                      "display_name": draft["p_display_name"], "birth_date": draft["p_birth_date"],
                      "about_me": draft["p_about"]}],
          "Draft profile was not persisted")
    edit = {**draft, "p_profile": profile, "p_version": drafts[0]["profile_version"],
            "p_about": "Updated synthetic introduction"}
    check(response_json(REST, draft_save, edit, rotated["access_token"], "Draft update failed") == profile,
          "Draft update returned a different profile")
    status, body, _ = request(REST, draft_save, edit, rotated["access_token"])
    check(status >= 400 and json.loads(body).get("code") == "40001", "Stale draft update was not rejected")
    drafts = response_json(REST, draft_list, {}, rotated["access_token"], "Updated draft could not be restored")
    check(len(drafts) == 1 and drafts[0]["profile_version"] == 2 and drafts[0]["about_me"] == edit["p_about"],
          "Draft update was not persisted")
    other = {"email": "member-" + secrets.token_hex(5) + "@example.test", "password": secrets.token_urlsafe(24)}
    check(request(AUTH, "/signup" + redirect, other)[0] == 200, "Second member signup failed")
    verify(mail_link(other["email"]))
    other_session = response_json(AUTH, "/token?grant_type=password", other, None, "Second member sign-in failed")
    other_access = other_session["access_token"]
    check(response_json(REST, draft_list, {}, other_access, "Second member profile list failed") == [],
          "Member received another member's draft")
    foreign_edit = {**edit, "p_version": drafts[0]["profile_version"], "p_display_name": "Wrong owner"}
    status, _, _ = request(REST, draft_save, foreign_edit, other_access)
    check(status == 403, f"Unexpected cross-account draft edit response (HTTP {status})")
    check(request(AUTH, "/logout?scope=local", {}, rotated["access_token"])[0] == 204, "Logout failed")
    check(request(AUTH, "/token?grant_type=refresh_token", {"refresh_token": rotated["refresh_token"]})[0] in (400, 401, 403),
          "Logged-out refresh session remained valid")

    verifier, challenge = pkce_proof()
    recovery = {"email": email, **challenge}
    check(request(AUTH, "/recover" + redirect, recovery)[0] == 200, "Recovery request failed")
    code = verify(mail_link(email, after=1)).get("code", [])
    check(len(code) == 1, "Recovery callback did not return a PKCE code")
    exchange = {"auth_code": code[0], "code_verifier": verifier}
    status, body, _ = request(AUTH, "/token?grant_type=pkce", exchange)
    check(status == 200, "Recovery PKCE exchange failed")
    recovery_token = json.loads(body)["access_token"]
    check("password" not in methods(recovery_token), "Recovery session claims password authentication")
    denied = response_json(REST, "/rpc/sm_member_entry", {}, recovery_token, "Recovery member-entry check failed")
    check(denied == [], "Recovery granted member entry")
    check(response_json(REST, draft_list, {}, recovery_token, "Recovery draft check failed") == [],
          "Recovery exposed a member draft")
    replay_status = request(AUTH, "/token?grant_type=pkce", exchange)[0]
    check(replay_status in (400, 401, 403, 404), f"Unexpected recovery replay response (HTTP {replay_status})")
    new_password = secrets.token_urlsafe(24)
    check(request(AUTH, "/user", {"password": new_password}, recovery_token, "PUT")[0] == 200,
          "Password replacement failed")
    reauthenticated = response_json(AUTH, "/token?grant_type=password", {"email": email, "password": new_password},
                                    None, "Sign in after password reset")
    exercise_submission(reauthenticated["access_token"], other_access, recovery_token, profile, drafts[0]["profile_version"])
    check(request(AUTH, "/token?grant_type=password", signup)[0] in (400, 401, 403),
          "Old password still signed in")
    check(request(AUTH, "/token?grant_type=password", {**signup, "password": new_password})[0] == 200,
          "Replacement password did not sign in")


def docker(*args, environment=None, input_text=None, check_result=True):
    return subprocess.run(
        ["docker", *args],
        env=environment,
        input=input_text,
        text=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=check_result,
        timeout=45,
    ).returncode == 0


def sql(database, *, command=None, file=None):
    args = ("exec", "-i", database, "psql", "-Xqw", "-v", "ON_ERROR_STOP=1",
            "-U", "postgres", "-h", "127.0.0.1", "-d", DB_NAME)
    if command:
        docker(*args, "-c", command)
    else:
        docker(*args, input_text=file.read_text(encoding="utf-8"))


def main(android_fixture):
    for image in IMAGES:
        check(docker("image", "inspect", image, check_result=False), "Missing cached image " + image)
    project = "sm-auth-" + secrets.token_hex(5)
    database, mail, auth, rest = (project + suffix for suffix in ("-db", "-mail", "-api", "-rest"))
    password = secrets.token_hex(24)
    dockerenv = {
        "POSTGRES_PASSWORD": password,
        "GOTRUE_DB_DATABASE_URL": f"postgres://postgres:{password}@{database}:5432/{DB_NAME}?sslmode=disable",
        "GOTRUE_JWT_SECRET": secrets.token_hex(48),
    }
    dockerenv["PGRST_JWT_SECRET"] = dockerenv["GOTRUE_JWT_SECRET"]
    dockerenv["PGRST_DB_URI"] = f"postgres://authenticator:{password}@{database}:5432/{DB_NAME}?sslmode=disable"
    env = {**os.environ, **dockerenv}
    docker("network", "create", project)
    try:
        docker("run", "-d", "--pull=never", "--name", database, "--network", project,
               "-e", "POSTGRES_PASSWORD", "-e", f"POSTGRES_DB={DB_NAME}", IMAGES[0], environment=env)
        wait_for(lambda: docker("exec", database, "pg_isready", "-h", "127.0.0.1", "-U", "postgres",
                                check_result=False), "Disposable PostgreSQL did not start")
        sql(database, file=SUPABASE / "test-fixtures/managed_boundary.sql")
        # GoTrue creates auth.users. The reusable SQL fixture supplies auth.uid and the Storage stand-ins.
        sql(database, command=f"DROP TABLE auth.users; ALTER ROLE postgres IN DATABASE {DB_NAME} SET search_path = auth, public")
        sql(database, command="CREATE ROLE service_role NOLOGIN BYPASSRLS;"
            "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated;"
            "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon, authenticated;"
            "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT EXECUTE ON FUNCTIONS TO anon, authenticated")
        docker("exec", "-i", database, "psql", "-Xqw", "-v", "ON_ERROR_STOP=1", "-U", "postgres", "-d", DB_NAME,
               input_text="\\getenv local_password POSTGRES_PASSWORD\n"
                          "CREATE ROLE authenticator LOGIN NOINHERIT PASSWORD :'local_password';\n"
                          "GRANT anon, authenticated TO authenticator;\n")
        docker("run", "-d", "--pull=never", "--name", mail, "--network", project,
               "-p", "127.0.0.1:55434:8025", IMAGES[1])
        settings = {
            "GOTRUE_API_HOST": "0.0.0.0",
            "GOTRUE_API_PORT": "9999",
            "API_EXTERNAL_URL": AUTH,
            "GOTRUE_SITE_URL": CALLBACK,
            "GOTRUE_URI_ALLOW_LIST": CALLBACK,
            "GOTRUE_DB_DRIVER": "postgres",
            "GOTRUE_DB_NAMESPACE": "auth",
            "GOTRUE_JWT_EXP": "3600",
            "GOTRUE_JWT_AUD": "authenticated",
            "GOTRUE_JWT_DEFAULT_GROUP_NAME": "authenticated",
            "GOTRUE_EXTERNAL_EMAIL_ENABLED": "true",
            "GOTRUE_EXTERNAL_EMAIL_MAGIC_LINK_ENABLED": "false",
            "GOTRUE_MAILER_AUTOCONFIRM": "false",
            "GOTRUE_MAILER_URLPATHS_CONFIRMATION": "/verify",
            "GOTRUE_MAILER_URLPATHS_RECOVERY": "/verify",
            "GOTRUE_PASSWORD_MIN_LENGTH": "12",
            "GOTRUE_SMTP_HOST": mail,
            "GOTRUE_SMTP_PORT": "1025",
            "GOTRUE_SMTP_ADMIN_EMAIL": "auth@example.test",
            "GOTRUE_SMTP_MAX_FREQUENCY": "0s",
        }
        docker("run", "-d", "--pull=never", "--name", auth, "--network", project, "-p", "127.0.0.1:55431:9999",
               "-e", "GOTRUE_DB_DATABASE_URL", "-e", "GOTRUE_JWT_SECRET",
               *(part for key, value in settings.items() for part in ("-e", f"{key}={value}")),
               IMAGES[2], environment=env)
        wait_for(lambda: request(AUTH, "/health")[0] == 200, "Disposable Auth did not start")
        for name in ("20261216000100_clean_install.sql", "20261216000200_security_hardening.sql",
                     "20261217000100_member_entry.sql", "20261217000200_member_drafts.sql",
                     "20261217000300_member_submission.sql", "20261217000400_staff_review.sql",
                     "20261217001300_community_declaration.sql"):
            sql(database, file=SUPABASE / "candidates" / name)
        sql(database, file=SUPABASE / "test-fixtures" / "member_onboarding.sql")
        docker("run", "-d", "--pull=never", "--name", rest, "--network", project, "-p", "127.0.0.1:55436:3000",
               "-e", "PGRST_DB_URI", "-e", "PGRST_JWT_SECRET", "-e", "PGRST_DB_SCHEMAS=public",
               "-e", "PGRST_DB_ANON_ROLE=anon", IMAGES[3], environment=env)
        wait_for(lambda: request(REST, "/")[0] == 200, "Disposable PostgREST did not start")
        if android_fixture:
            print("Android fixture ready. GoTrue 55431, Mailpit 55434, PostgREST 55436. Stop with Ctrl+C or stdin EOF.",
                  flush=True)
            try:
                sys.stdin.read()
            except KeyboardInterrupt:
                pass
        else:
            exercise()
            print("Confirmed signup, passwordless request denial, guarded drafts, rotation, logout, PKCE recovery, consent, privacy and member review status passed.")
    finally:
        docker("rm", "-f", "-v", rest, auth, mail, database, check_result=False)
        docker("network", "rm", project, check_result=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--android-fixture", action="store_true",
                        help="keep the clean local stack running until Ctrl+C or stdin EOF")
    args = parser.parse_args()
    try:
        main(args.android_fixture)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        # Request URLs, response bodies and Docker environment can contain ephemeral credentials.
        raise SystemExit(str(error) if type(error) is RuntimeError else "Isolated Auth fixture failed") from None
