"""Run one bounded photo processing and cleanup batch on the disposable loopback fixture."""

import argparse
import base64
import hashlib
from http.client import HTTPException
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import time
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener


BUCKET = "profile-media"
MAX_BYTES = 2 * 1024 * 1024
MAX_RESPONSE = 64 * 1024
ISSUER = "shubhmangal-photo-worker-fixture"
UUID = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
OBJECT_PATH = re.compile(rf"member-photo/{UUID}/(?:incoming|normalized)\.jpg")
ORIGIN = re.compile(r"http://127\.0\.0\.1:([1-9][0-9]{0,4})")
SOURCE = Path(__file__).with_name("NormalizePhoto.java").resolve()


class WorkerError(Exception):
    """A processing or fixture error without private request details."""


class TemporaryTransportFailure(WorkerError):
    pass


class InvalidPhoto(WorkerError):
    pass


class OversizedResponse(WorkerError):
    pass


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *_args, **_kwargs):
        return None


def local_origin(value):
    match = ORIGIN.fullmatch(value)
    if not match or int(match[1]) > 65535:
        raise WorkerError("Use a direct HTTP origin on 127.0.0.1 with an explicit port.")
    return value


def fixture_token(token):
    try:
        if len(token) > 4096 or not re.fullmatch(r"[\w-]+\.[\w-]+\.[\w-]+", token, re.ASCII):
            raise ValueError
        payload = token.split(".")[1]
        claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
        if claims["iss"] != ISSUER or claims["role"] != "service_role" or type(claims["exp"]) is not int or claims["exp"] <= time.time():
            raise ValueError
    except (TypeError, ValueError, KeyError, UnicodeError) as error:
        raise WorkerError("Provide a current service token from the disposable photo fixture.") from error
    # Only the isolated services validate the signature. The claim check prevents using hosted credentials by mistake.
    return token


def processing_job(row):
    if not isinstance(row, dict) or not isinstance(row.get("photo_id"), str) or not re.fullmatch(UUID, row["photo_id"]):
        raise WorkerError("Processing job has an invalid photo ID.")
    root = f"member-photo/{row['photo_id']}"
    if row.get("bucket") != BUCKET or row.get("input_path") != root + "/incoming.jpg" or row.get("normalized_path") != root + "/normalized.jpg":
        raise WorkerError("Processing job contains an out-of-scope object path.")
    return row


def cleanup_job(row):
    if not isinstance(row, dict) or row.get("bucket") != BUCKET or not isinstance(row.get("path"), str) or not OBJECT_PATH.fullmatch(row["path"]):
        raise WorkerError("Cleanup job contains an out-of-scope object path.")
    return row["path"]


class FixtureApi:
    def __init__(self, rest, storage, token):
        self.rest = local_origin(rest)
        self.storage = local_origin(storage)
        self.token = fixture_token(token)
        self.opener = build_opener(ProxyHandler({}), NoRedirect())

    def request(self, url, method, body=None, content_type=None, limit=MAX_RESPONSE, headers=None):
        request_headers = {"Authorization": "Bearer " + self.token, "Accept-Encoding": "identity", **(headers or {})}
        if content_type:
            request_headers["Content-Type"] = content_type
        request = Request(url, data=body, method=method, headers=request_headers)
        try:
            try:
                response = self.opener.open(request, timeout=5)
            except HTTPError as error:
                response = error
            with response:
                if response.code in (408, 502, 503, 504):
                    raise TemporaryTransportFailure(f"An isolated local service returned HTTP {response.code}.")
                if not 200 <= response.code < 300:
                    return response.code, b""
                if response.headers.get("Content-Encoding", "identity").lower() != "identity":
                    raise WorkerError("The local service returned an encoded response.")
                advertised_size = response.headers.get("Content-Length")
                expected_size = int(advertised_size) if advertised_size and advertised_size.isdecimal() else None
                if expected_size is not None and expected_size > limit:
                    raise OversizedResponse("Worker response exceeded its byte limit.")
                payload = bytearray()
                deadline = time.monotonic() + 8
                while len(payload) <= limit:
                    chunk = response.read1(min(64 * 1024, limit + 1 - len(payload)))
                    if not chunk:
                        break
                    payload.extend(chunk)
                    if time.monotonic() > deadline:
                        raise TemporaryTransportFailure("A local service response timed out.")
                if len(payload) > limit:
                    raise OversizedResponse("Worker response exceeded its byte limit.")
                if expected_size is not None and expected_size != len(payload):
                    raise TemporaryTransportFailure("The local service response ended early.")
                return response.code, bytes(payload)
        except (URLError, OSError, HTTPException) as error:
            raise TemporaryTransportFailure("Could not reach an isolated local service.") from error

    def rpc(self, name, arguments):
        status, data = self.request(f"{self.rest}/rpc/{name}", "POST", json.dumps(arguments).encode(), "application/json")
        if not 200 <= status < 300:
            raise WorkerError(f"A local photo RPC returned HTTP {status}.")
        try:
            return json.loads(data) if data else None
        except ValueError as error:
            raise WorkerError("A local photo RPC returned an invalid response.") from error

    def jobs(self, name, limit, validate):
        response = self.rpc(name, {"p_limit": limit})
        if not isinstance(response, list) or len(response) > limit:
            raise WorkerError("The worker queue returned an unexpected response.")
        return [validate(row) for row in response]

    def get_photo(self, path):
        if not OBJECT_PATH.fullmatch(path):
            raise WorkerError("Invalid private photo path.")
        status, data = self.request(f"{self.storage}/object/authenticated/{BUCKET}/{path}", "GET", limit=MAX_BYTES)
        if status != 200:
            raise WorkerError(f"Private photo download returned HTTP {status}.")
        return data

    def put_derivative(self, path, data):
        if not OBJECT_PATH.fullmatch(path) or not path.endswith("/normalized.jpg") or not 0 < len(data) <= MAX_BYTES:
            raise WorkerError("Invalid private photo derivative.")
        status, _ = self.request(f"{self.storage}/object/{BUCKET}/{path}", "POST", data, "image/jpeg",
                                 headers={"x-upsert": "false", "cache-control": "private, no-store"})
        if status in (400, 409):
            # A retry can find an immutable derivative from a completed write with an interrupted attestation.
            if self.get_photo(path) != data:
                raise WorkerError("A conflicting private derivative already exists.")
        elif not 200 <= status < 300:
            raise WorkerError(f"Private photo upload returned HTTP {status}.")

    def cleanup(self, paths):
        if not paths:
            return
        if len(paths) > 50 or any(not OBJECT_PATH.fullmatch(path) for path in paths):
            raise WorkerError("Invalid private photo cleanup paths.")
        status, _ = self.request(f"{self.storage}/object/{BUCKET}", "DELETE",
                                 json.dumps({"prefixes": paths}).encode(), "application/json")
        if not 200 <= status < 300:
            raise WorkerError(f"Private photo cleanup returned HTTP {status}.")


def java_environment():
    # The codec runs without the service token or JVM argument overrides in its environment.
    keep = {"path", "systemroot", "windir", "temp", "tmp", "tmpdir", "lang", "lc_all"}
    return {key: value for key, value in os.environ.items() if key.lower() in keep}


class Normalizer:
    def __init__(self, build_dir):
        self.build_dir = build_dir
        try:
            result = subprocess.run(["javac", "--release", "17", "-d", build_dir, str(SOURCE)], cwd=build_dir,
                                    env=java_environment(), capture_output=True, check=False, timeout=25)
        except (OSError, subprocess.TimeoutExpired) as error:
            raise WorkerError("JDK 17 tooling is required to build the local photo decoder.") from error
        if result.returncode != 0:
            raise WorkerError("The local photo decoder failed to build with javac.")

    def normalize(self, raw):
        if not 0 < len(raw) <= MAX_BYTES:
            raise InvalidPhoto("The input photo exceeded its byte budget or was empty.")
        try:
            result = subprocess.run(["java", "-Xms16m", "-Xmx96m", "-Djava.awt.headless=true", "-cp", self.build_dir,
                                     "NormalizePhoto"], cwd=self.build_dir, input=raw, env=java_environment(),
                                    capture_output=True, check=False, timeout=10)
        except subprocess.TimeoutExpired as error:
            raise WorkerError("The local photo decoder timed out.") from error
        except OSError as error:
            raise WorkerError("The local photo decoder could not start.") from error
        if result.returncode == 2:
            raise InvalidPhoto("The input was not a supported bounded JPEG.")
        if result.returncode != 0 or not 8 < len(result.stdout) <= MAX_BYTES + 8:
            raise WorkerError("The local photo decoder could not produce an image.")
        width, height = struct.unpack_from(">II", result.stdout)
        if not 0 < width <= 1600 or not 0 < height <= 1600:
            raise WorkerError("The local photo decoder returned unexpected dimensions.")
        return width, height, result.stdout[8:]


def run_batch(api, normalizer, limit, cleanup_limit):
    jobs = api.jobs("sm_profile_photo_processing_jobs", limit, processing_job)
    completed, rejected, failed = 0, 0, 0
    for job in jobs:
        photo = job["photo_id"]
        try:
            try:
                source = api.get_photo(job["input_path"])
                width, height, derivative = normalizer.normalize(source)
            except (InvalidPhoto, OversizedResponse):
                api.rpc("sm_reject_unprocessable_profile_photo", {"p_photo": photo})
                rejected += 1
                continue
            api.put_derivative(job["normalized_path"], derivative)
            api.rpc("sm_register_validated_profile_photo", {"p_photo": photo,
                    "p_sha256": hashlib.sha256(derivative).hexdigest(), "p_width": width, "p_height": height})
            completed += 1
        except WorkerError:
            failed += 1
    cleanup = api.jobs("sm_profile_photo_cleanup_jobs", cleanup_limit, cleanup_job)
    api.cleanup(cleanup)
    return completed, rejected, failed, len(cleanup)


def run_watched_batch(api, normalizer, limit, cleanup_limit):
    for wait in (1, 2):
        try:
            return run_batch(api, normalizer, limit, cleanup_limit)
        except TemporaryTransportFailure:
            time.sleep(wait)
    return run_batch(api, normalizer, limit, cleanup_limit)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--limit", type=int, default=25, choices=range(1, 26), metavar="1-25")
    parser.add_argument("--cleanup-limit", type=int, default=50, choices=range(1, 51), metavar="1-50")
    parser.add_argument("--watch", action="store_true", help="poll the disposable fixture for up to 30 minutes")
    args = parser.parse_args()
    try:
        api = FixtureApi(os.environ.get("PHOTO_WORKER_REST_URL", "http://127.0.0.1:55446"),
                         os.environ.get("PHOTO_WORKER_STORAGE_URL", "http://127.0.0.1:55437"),
                         os.environ.get("PHOTO_WORKER_SERVICE_TOKEN", ""))
        with tempfile.TemporaryDirectory(prefix="sm-photo-worker-") as directory:
            normalizer = Normalizer(directory)
            deadline = time.monotonic() + 30 * 60
            poll = run_watched_batch if args.watch else run_batch
            while True:
                outcome = poll(api, normalizer, args.limit, args.cleanup_limit)
                completed, rejected, failed, cleanup = outcome
                if any(outcome) or not args.watch:
                    print(f"Photo worker batch. Validated {completed}, rejected {rejected}, failed {failed}, cleanup requested for {cleanup}.", flush=True)
                if not args.watch or time.monotonic() >= deadline:
                    return 1 if failed else 0
                time.sleep(3)
    except KeyboardInterrupt:
        return 0
    except WorkerError as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
