# Flutter and Dart UI architecture

The Flutter app runs on Android and Windows. [SessionView](../lib/main.dart) validates the gateway address and establishes a session by requesting the job collection. The in-process [Dart Gateway](../lib/gateway.dart) sends HTTP requests with the account's bearer token. [Recordings](../lib/recordings.dart) presents the collection and selected job, manages upload and delete actions, and refreshes through the gateway. The [recording player](../lib/recording_player.dart) handles playback of the original WAV.

Walk through connection, collection, selection and refresh using the [session and refresh diagram](session-and-refresh.mmd). The [software architecture](../../../docs/system/software-architecture.md#app-session-and-refresh-state) documents refresh and layout behavior. The [design specification](../../../docs/system/software-design-specification.md#ui-wireframes) contains the wireframes.
