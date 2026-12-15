# Flutter app

See the [UI architecture and session flow](docs/architecture.md).

Runs on Android and Windows. The in-process Dart gateway authenticates to the Nano API using a provisioned account token. The app polls saved collections and job details every three seconds while open. The platform file picker streams selected WAV files to the API.

From this directory use `flutter pub get`, `flutter analyze`, and `flutter test`. Run with `flutter run -d windows` or select a connected Android device with `flutter devices` and `flutter run -d DEVICE_ID`. Enter the Nano HTTPS origin and your token. On a same-host desktop development setup the app also accepts loopback HTTP.

Verify the shared and private tabs, file upload, progress, result highlights, and deletion. Use two tokens to verify private records stay with the uploading account.

Select a recording and choose **Play audio** in the detail panel to listen to its original WAV. Use the same control to pause and resume. On a narrow screen, the control appears in the recording detail view. The app fetches the WAV with the account token on first play, uses a temporary local copy, and releases playback when the detail panel closes or the selected recording changes. For verification, play a known private upload or shared recording and switch to another recording while it is playing.

## Run and Debug in Visual Studio Code

Open the repository root with the Flutter extension installed. In **Run and Debug**, select a profile and press F5.

- **Audio Translator: Engineering Docs** opens the engineering site in Edge.
- **Start** launches Flutter on the selected device and attaches Python Debugger to the gateway, ingestion, transcription and text-processing containers. Install both extensions. Have Docker running with Compose support, populate the repository root's `.env` from `.env.example`, and provision the [model runtime](../../infra/models/README.md) for the local Linux containers to process WAV files. With the default bind and TLS settings, enter `http://127.0.0.1:8000` and a token from `APP_TOKENS`.

On Windows, use **Flutter: Launch Emulator** if needed, then **Flutter: Select Device** before pressing F5. Start restores port 8000 forwarding for the selected emulator with ADB after Compose starts. Use the same loopback address on Android and Windows. Run Start again after restarting the emulator. Selecting Windows skips ADB.

If the full-stack launch stalls, check the **Start Audio Translator backend** terminal. Follow the [manual startup commands](../../README.md#local-full-stack-development-on-windows) or the [Windows Docker troubleshooting guide](../../docs/release-and-deployment/windows-docker-startup.md). To connect to an already-running backend, run `flutter run -d windows` from this directory and enter the same server address and token.

The backend stays running after the debug session ends. Run `docker compose down` from the repository root to stop it. Named volumes retain database and audio data.

For a fresh local `.env`, copy `.env.example` and fill each blank password and `INGESTION_KEY` with its own random URL-safe value. In `APP_TOKENS`, map an account ID such as `local-tester` to a separate random token of at least 24 characters. Paste that token value into the app's **Access token** field.

## Completion alerts

Riverpod owns the authenticated gateway session. The open collection shows newly completed filenames after a refresh. To opt into closed-app delivery, sign in and select the bell. Closing the app preserves the subscription. Signing back in renews it. Select the bell again or sign out while online to remove it. If offline, alerts may continue until you reconnect and unsubscribe.

Configure the [gateway](../../services/gateway/README.md#native-push) first. For Android, register com.normansolutions.audio_translator with Firebase. In the ignored android/app/src/main/res/values/firebase.xml, add a resources element with string entries for google_app_id (mobile SDK app ID), google_api_key, gcm_defaultSenderId (project number) and project_id from the matching Firebase client. Rebuild and allow notification permission on a Google Play services device.

For Windows, distribute a signed MSIX with the Partner Center package identity matching the WNS credentials and toast notifications enabled. The unpackaged F5 build supports in-app alerts only. To check delivery, enable the bell, upload a WAV, close the app before processing completes and check for a generic OS alert. Repeat after disabling alerts and with another account's private upload to verify isolation.
