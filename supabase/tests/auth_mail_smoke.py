"""Disposable local Auth protocol check. Run with Docker and the listed images cached."""

import base64
import hashlib
import html
import json
import os
import re
import secrets
import subprocess
import time
import urllib.error
import urllib.parse
import urllib.request


AUTH = "http://127.0.0.1:55431"
MAIL = "http://127.0.0.1:55434"
CALLBACK = "http://127.0.0.1:55435/auth/callback"
IMAGES = (
    "postgres:15-alpine",
    "public.ecr.aws/supabase/mailpit:v1.31.3",
    "public.ecr.aws/supabase/gotrue:v2.199.0",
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


def exercise():
    email = "member-" + secrets.token_hex(5) + "@example.test"
    password = secrets.token_urlsafe(24)
    signup = {"email": email, "password": password}
    redirect = "?" + urllib.parse.urlencode({"redirect_to": CALLBACK})
    check(request(AUTH, "/signup" + redirect, {**signup, "password": "short"})[0] >= 400,
          "Short password was accepted")
    status, failure_body, _ = request(AUTH, "/signup" + redirect, signup)
    if status != 200:
        code = json.loads(failure_body).get("error_code")
        known = {"unexpected_failure", "email_address_invalid", "email_address_not_authorized",
                 "over_email_send_rate_limit", "signup_disabled", "weak_password", "validation_failed"}
        raise RuntimeError(f"Signup failed (HTTP {status}, {code if code in known else 'unclassified'})")
    check(request(AUTH, "/token?grant_type=password", signup)[0] in (400, 401, 403),
          "Unconfirmed member received a password session")
    confirmation = mail_link(email)
    verify(confirmation)
    status, body, _ = request(AUTH, "/token?grant_type=password", signup)
    check(status == 200, "Confirmed member could not sign in")
    first = json.loads(body)
    check("password" in methods(first["access_token"]), "Password session has no password authentication method")
    status, body, _ = request(AUTH, "/token?grant_type=refresh_token", {"refresh_token": first["refresh_token"]})
    check(status == 200, "Refresh failed")
    rotated = json.loads(body)
    check(rotated["refresh_token"] != first["refresh_token"], "Refresh token did not rotate")
    check(request(AUTH, "/logout?scope=local", {}, rotated["access_token"])[0] == 204, "Logout failed")
    check(request(AUTH, "/token?grant_type=refresh_token", {"refresh_token": rotated["refresh_token"]})[0] in (400, 401, 403),
          "Logged-out refresh session remained valid")

    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    recovery = {"email": email, "code_challenge": challenge, "code_challenge_method": "s256"}
    check(request(AUTH, "/recover" + redirect, recovery)[0] == 200, "Recovery request failed")
    code = verify(mail_link(email, after=1)).get("code", [])
    check(len(code) == 1, "Recovery callback did not return a PKCE code")
    exchange = {"auth_code": code[0], "code_verifier": verifier}
    status, body, _ = request(AUTH, "/token?grant_type=pkce", exchange)
    check(status == 200, "Recovery PKCE exchange failed")
    recovery_token = json.loads(body)["access_token"]
    check("password" not in methods(recovery_token), "Recovery session claims password authentication")
    replay_status = request(AUTH, "/token?grant_type=pkce", exchange)[0]
    check(replay_status in (400, 401, 403, 404), f"Unexpected recovery replay response (HTTP {replay_status})")
    new_password = secrets.token_urlsafe(24)
    check(request(AUTH, "/user", {"password": new_password}, recovery_token, "PUT")[0] == 200,
          "Password replacement failed")
    check(request(AUTH, "/token?grant_type=password", signup)[0] in (400, 401, 403),
          "Old password still signed in")
    check(request(AUTH, "/token?grant_type=password", {**signup, "password": new_password})[0] == 200,
          "Replacement password did not sign in")


def docker(*args, environment=None, check_result=True):
    return subprocess.run(
        ["docker", *args],
        env=environment,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=check_result,
        timeout=45,
    ).returncode == 0


def main():
    for image in IMAGES:
        check(docker("image", "inspect", image, check_result=False), "Missing cached image " + image)
    project = "sm-auth-" + secrets.token_hex(5)
    database, mail, auth = (project + suffix for suffix in ("-db", "-mail", "-api"))
    password = secrets.token_hex(24)
    dockerenv = {
        "POSTGRES_PASSWORD": password,
        "GOTRUE_DB_DATABASE_URL": f"postgres://postgres:{password}@{database}:5432/postgres?sslmode=disable",
        "GOTRUE_JWT_SECRET": secrets.token_hex(48),
    }
    env = {**os.environ, **dockerenv}
    docker("network", "create", project)
    try:
        docker("run", "-d", "--pull=never", "--name", database, "--network", project,
               "-e", "POSTGRES_PASSWORD", IMAGES[0], environment=env)
        wait_for(lambda: docker("exec", database, "pg_isready", "-h", "127.0.0.1", "-U", "postgres",
                                check_result=False), "Disposable PostgreSQL did not start")
        docker("exec", database, "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1",
               "-c", "CREATE SCHEMA auth",
               "-c", "ALTER ROLE postgres IN DATABASE postgres SET search_path = auth, public")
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
            "GOTRUE_EXTERNAL_EMAIL_ENABLED": "true",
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
        exercise()
        print("Confirmed signup, password login, token rotation, logout and PKCE password recovery passed.")
    finally:
        docker("rm", "-f", "-v", auth, mail, database, check_result=False)
        docker("network", "rm", project, check_result=False)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        # Request URLs, response bodies and Docker environment can contain ephemeral credentials.
        raise SystemExit(str(error) if type(error) is RuntimeError else "Isolated Auth fixture failed") from None
