# Isolated private photo worker

The worker runs one bounded batch on a disposable Supabase fixture using Python 3.11+ and JDK 17. It reserves no hosted resources and installs no Python or Java libraries. It reads only matching jobs in the private `profile-media` bucket under `member-photo/<photo UUID>/`. The input is `incoming.jpg`, and the output is an immutable `normalized.jpg` in the same reservation.

## Run on the disposable fixture

1. Start the isolated photo fixture with the private photo candidate, PostgREST and Supabase Storage. Use synthetic images and accounts only.
2. The fixture runner supplies an ephemeral service-role JWT with issuer `shubhmangal-photo-worker-fixture` through `PHOTO_WORKER_SERVICE_TOKEN`. Keep it in the test process environment. The worker's local issuer check guards against accidental credential misuse. PostgREST and Storage validate the signature and role.
3. From the repository root run `python -B tools/photo-worker/photo_worker.py`. The direct REST and Storage defaults are `http://127.0.0.1:55446` and `http://127.0.0.1:55437`. Local fixture runs can override them through `PHOTO_WORKER_REST_URL` and `PHOTO_WORKER_STORAGE_URL`. The worker accepts only HTTP loopback origins with an explicit port and refuses redirects and environment proxies. Use `--limit` and `--cleanup-limit` for smaller batches.

For an interactive Android test, use `--watch` to reuse the compiled decoder and poll the disposable services every three seconds. Stop when the test is complete. Watch mode also exits after 30 minutes.

Each batch accepts up to 25 processing jobs and 50 cleanup objects. The worker bounds input and output to 2 MiB, checks JPEG markers and source dimensions up to 4096 pixels per side, and decodes in a time- and heap-limited headless JDK process. It applies valid EXIF orientation, removes the source metadata and encodes a new sRGB JPEG with a maximum dimension of 1600 pixels. It writes the derivative without overwrite permission and attests its SHA-256 and dimensions only after Storage confirms the write. On retry it requires an existing derivative to match byte for byte before attesting.

Definitively unsupported or oversized inputs are rejected through the worker-only RPC. A failed Storage write or attestation leaves the job for retry and makes the worker exit nonzero. Batches report counts without printing private media identifiers, object paths or credentials. Cleanup deletes only the paths returned by the worker-only RPC through the Storage API.

## Validation

From this directory, run `python -B -m unittest -v` for path confinement, request order, cleanup, malformed-input rejection and conflict handling. On Windows, compile and run the JDK tests in a disposable directory.

```powershell
$photoTestBuild = Join-Path ([IO.Path]::GetTempPath()) ('sm-photo-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $photoTestBuild | Out-Null
javac --release 17 -Xlint:all -d $photoTestBuild NormalizePhoto.java NormalizePhotoTest.java
if ($LASTEXITCODE -eq 0) { java '-Djava.awt.headless=true' -Xmx96m -cp $photoTestBuild NormalizePhotoTest }
```

The JDK check covers real progressive JPEG decoding, EXIF orientation, resize and metadata removal. It rejects oversized, malformed, truncated and non-JPEG input. The isolated API smoke must separately prove Storage ownership, raw and derivative cleanup, and attestation over the real service boundary before rollout review. Hosted deployment requires separate founder approval, an operating and retry policy, a patched JDK and a tightly controlled service credential.
