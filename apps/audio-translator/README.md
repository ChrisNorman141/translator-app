# Flutter app

See the [UI architecture and session flow](docs/architecture.md).

Runs on Android and Windows. The in-process Dart gateway authenticates to the Nano API using a provisioned account token. The app listens for local gateway events and reconciles every 15 seconds. The file picker stages WAVs in an encrypted queue.

From this directory use `flutter pub get`, `flutter analyze`, and `flutter test`. Run with `flutter run -d windows` or select a connected Android device with `flutter devices` and `flutter run -d DEVICE_ID`. Enter the Nano HTTPS origin and your token. On a same-host desktop development setup the app also accepts loopback HTTP.

Verify the shared and private tabs, file upload, progress, result highlights, and deletion. Use two tokens to verify private records stay with the uploading account.

Select a recording and choose **Play audio** in the detail panel to listen to its original WAV. Use the same control to pause and resume. On a narrow screen, the control appears in the recording detail view. The app fetches the WAV with the account token on first play, keeps an encrypted copy for offline replay, and releases the temporary playback file when the detail panel closes or the selected recording changes. For verification, play a known private upload or shared recording and switch to another recording while it is playing.

## Run and Debug in Visual Studio Code

Open the repository root with the Flutter extension installed. In **Run and Debug**, select a profile and press F5.

- **Audio Translator: Engineering Docs** opens the engineering site in Edge.
- **Start** launches Flutter on the selected device and attaches Python Debugger to the gateway, ingestion, transcription and text-processing containers. Install both extensions. Have Docker running with Compose support, populate the repository root's `.env` from `.env.example`, and provision the [model runtime](../../infra/models/README.md) for the local Linux containers to process WAV files. With the default bind and TLS settings, enter `http://127.0.0.1:8000` and a token from `APP_TOKENS`.

On Windows, use **Flutter: Launch Emulator** if needed, then **Flutter: Select Device** before pressing F5. Start restores port 8000 forwarding for the selected emulator with ADB after Compose starts. Use the same loopback address on Android and Windows. Run Start again after restarting the emulator. Selecting Windows skips ADB.

If the full-stack launch stalls, check the **Start Audio Translator backend** terminal. Follow the [manual startup commands](../../README.md#local-full-stack-development-on-windows) or the [Windows Docker troubleshooting guide](../../docs/release-and-deployment/windows-docker-startup.md). To connect to an already-running backend, run `flutter run -d windows` from this directory and enter the same server address and token.

The backend stays running after the debug session ends. Run `docker compose down` from the repository root to stop it. Named volumes retain database and audio data.

For a fresh local `.env`, copy `.env.example` and fill each blank password and `INGESTION_KEY` with its own random URL-safe value. In `APP_TOKENS`, map an account ID such as `local-tester` to a separate random token of at least 24 characters. Paste that token value into the app's **Access token** field.

## Completion alerts

Select the bell to enable native notifications. On Android, allow notification permission. A foreground service shows an ongoing listener notification while the signed-in app is active or minimised. Tap a completion to open that result. Windows uses the notification area. The history button lists new completions since the first sync and opens the selected result. Closing the app, force-stopping it or losing LAN access can interrupt delivery. On the next sync the app compares saved and current statuses to recover missed completions still on the server. No cloud account or internet access is needed.

## Working without the Nano

Sign in once while connected. Re-enter the same server origin and token to unlock the saved collection offline. The app saves completed results automatically and WAVs on first playback. A disconnected user can select new WAVs, see the pending count and cancel the first waiting upload. Retries reuse the same upload ID. Deletion requires the Nano. The app retries automatically while open or you can select Retry.

The application support directory contains AES-GCM encrypted snapshots, results, audio and pending uploads scoped to the server origin and high-entropy token. Sign-out stops listening but retains encrypted data for the next sign-in. A revoked token can still unlock previously cached data without the Nano. Clear app data before handing over a device, after syncing pending uploads. Rotating the token makes prior local content inaccessible with the new token.

Verify with internet disconnected and LAN available. Enable alerts, upload a WAV and minimise the app. Check the OS notification and history. Play the recording once, disconnect from the LAN, reopen using the same credentials, replay it and queue another WAV. Reconnect and verify one new job and no duplicate alerts.
