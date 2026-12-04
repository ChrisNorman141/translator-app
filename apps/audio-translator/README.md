# Flutter app

Runs on Android and Windows. The in-process Dart gateway authenticates to the Nano API using a provisioned account token. The app polls saved collections and job details every three seconds while open. The platform file picker streams selected WAV files to the API.

From this directory use `flutter pub get`, `flutter analyze`, and `flutter test`. Run with `flutter run -d windows` or select a connected Android device with `flutter devices` and `flutter run -d DEVICE_ID`. Enter the Nano HTTPS origin and your token. On a same-host desktop development setup the app also accepts loopback HTTP.

Verify the shared and private tabs, file upload, progress, result highlights, and deletion. Use two tokens to verify private records stay with the uploading account.
