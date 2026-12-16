# Development guide

## Windows toolchain observed on 16 December 2026

| Component | Evidence | Follow-up |
| --- | --- | --- |
| Git | Git for Windows 2.47.1. Fetch and remote ref listing succeeded. | Git Credential Manager is configured. Verify push with the remote ref. |
| Java | Microsoft OpenJDK and `javac` 17.0.14 on PATH. The inherited `JAVA_HOME` runs Oracle JDK 24.0.1. | Align the Gradle shell, Android Studio and CI on the selected JDK. JDK 17 worked for the cached Gradle launch checks. |
| Android SDK | `ANDROID_HOME` and `ANDROID_SDK_ROOT` point to the same SDK. API 33–36 and Build Tools 34.0.0, 35.0.0, 35.0.1 and 36.0.0 are present. Build Tools 36.0.0 `aapt2` launched. | Select the project SDK when pinning the Android toolchain. |
| SDK tools and Studio | Command-line Tools 17.0 ran with an SDK metadata version warning. Android Studio is listed in Windows Start apps. | Check Studio startup and Gradle JDK at first project sync. Update the free command-line tools if the metadata warning prevents package management. |
| Gradle | Cached 9.1.0 and 9.2.0 launched with JDK 17. No repository wrapper or standalone Gradle command on PATH. | Commit the wrapper with its distribution checksum after selecting a compatible stable AGP, Gradle, Kotlin and Compose set. |
| Device | ADB 35.0.2 ran and enumerated zero devices. Emulator system images exist for API 30 and 33–35. The emulator listed no AVDs. | Create a free AVD in Device Manager or attach a physical Android device via USB debugging. |
| Backend tools | Supabase CLI 2.15.5, PostgreSQL client 18.1 and Docker client 27.5.1 are present. The Docker daemon was unavailable. | Check a free local container runtime and daemon before isolated backend tests. Verify Supabase CLI compatibility then. |

For this workstation, use the JDK 17 already on PATH to align PowerShell for a future Gradle run. This sets `JAVA_HOME` for the current shell. Check that `javac -version` reports 17 before setting it.

```powershell
javac -version
$env:JAVA_HOME = Split-Path -Parent (Split-Path -Parent (Get-Command javac).Source)
& "$env:JAVA_HOME/bin/java.exe" -version
```

Confirm compatibility when selecting versions. [Android build JDK documentation](https://developer.android.com/build/jdks) · [Gradle compatibility matrix](https://docs.gradle.org/current/userguide/compatibility.html)

## Git and local configuration

1. Inspect `git status --short --branch`, then fetch. Update a clean local branch with a fast-forward only. Preserve existing edits and investigate divergence before proceeding.
2. Use a descriptive `codex/` feature branch for substantial changes after the initial `main` commit. Validate the slice, update the backlog and changelog, use Conventional Commits, and push the validated milestone. Verify the hash at the remote ref.
3. Keep local SDK paths in ignored `local.properties`. [.env.example](../.env.example) documents the future Supabase settings with blank values. Set the URL and publishable key locally only when integration begins. Do not commit credentials or signing material.

## Next slice · Native Android foundation

Build a single Gradle app module in Kotlin with a Jetpack Compose Material 3 theme and one launch screen. Keep the build independent of Supabase access and production config. Add dependencies only for the agreed slice.

The slice is complete when all of the following hold.

- The pinned wrapper and toolchain sync from a clean clone. The app builds a debug APK with the approved brand sources and proposed theme roles. The launcher opens on one emulator or device and handles system back.
- The launch screen uses Android string resources, supports TalkBack and large text, and has usable contrast. Verify English, Marathi and Kannada resources and navigation on the test device.
- `.\gradlew.bat assembleDebug lintDebug testDebugUnitTest` passes locally. Use GitHub Actions within the repository's included runner quota. Use local validation if hosted quota is unavailable. Record actual outcomes in the milestone report.

Start read-only Supabase reconciliation before the first authenticated client slice. Device testing, app build, Android lint and application tests start with the Android foundation.
