# Flutter app

See the [UI architecture and session flow](docs/architecture.md).

Runs on Android and Windows. The in-process Dart gateway authenticates to the Nano API using a provisioned account token. The app polls saved collections and job details every three seconds while open. The platform file picker streams selected WAV files to the API.

From this directory use `flutter pub get`, `flutter analyze`, and `flutter test`. Run with `flutter run -d windows` or select a connected Android device with `flutter devices` and `flutter run -d DEVICE_ID`. Enter the Nano HTTPS origin and your token. On a same-host desktop development setup the app also accepts loopback HTTP.

Verify the shared and private tabs, file upload, progress, result highlights, and deletion. Use two tokens to verify private records stay with the uploading account.

Select a recording and choose **Play audio** in the detail panel to listen to its original WAV. Use the same control to pause and resume. On a narrow screen, the control appears in the recording detail view. The app fetches the WAV with the account token on first play, uses a temporary local copy, and releases playback when the detail panel closes or the selected recording changes. For verification, play a known private upload or shared recording and switch to another recording while it is playing.

## Run and Debug in Visual Studio Code

Open the repository root with the Flutter extension installed. In **Run and Debug**, select a profile and press F5.

- **Audio Translator: Frontend Only** launches Flutter on the selected device without starting Docker. You can inspect the connection screen offline, or connect to an existing gateway to exercise signed-in screens. Run `flutter test` from this directory for automated widget tests without a backend.
- **Audio Translator: Full Stack (Windows)** starts the local Compose services before launching the Windows client. Have Docker running with Compose support, populate the repository root's `.env` from `.env.example`, and provision the [model runtime](../../infra/models/README.md) for the local Linux containers to process WAV files. With the default bind and TLS settings, enter `http://127.0.0.1:8000` and a token from `APP_TOKENS`.
- **Audio Translator: Debug Flutter widget test** launches the sign-in validation test with breakpoints. Use **Terminal → Run Task → Audio Translator: Run Flutter tests** for the entire widget suite. See the [developer training guide](../../docs/engineering-management/developer-training.md) for production-like app checks.

If the full-stack launch stalls, check the **Start Audio Translator backend** terminal. Follow the [manual startup commands](../../README.md#local-full-stack-development-on-windows) or the [Windows Docker troubleshooting guide](../../docs/release-and-deployment/windows-docker-startup.md). To connect to an already-running backend, use **Audio Translator: Frontend Only** and enter the same server address and token.

The backend stays running after the debug session ends. Run `docker compose down` from the repository root to stop it. Named volumes retain database and audio data.

For a fresh local `.env`, copy `.env.example` and fill each blank password and `INGESTION_KEY` with its own random URL-safe value. In `APP_TOKENS`, map an account ID such as `local-tester` to a separate random token of at least 24 characters. Paste that token value into the app's **Access token** field.
