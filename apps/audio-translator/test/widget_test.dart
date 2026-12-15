import 'package:audio_translator/gateway.dart';
import 'package:audio_translator/main.dart';
import 'package:audio_translator/recordings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Rejects plain HTTP for a remote Nano', (tester) async {
    await tester.pumpWidget(const AudioTranslatorApp());
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'http://nano.example');
    await tester.enterText(fields.at(1), 'a-test-token');
    await tester.tap(find.text('Connect'));
    await tester.pump();

    expect(
      find.text('Enter an HTTPS server address and an access token.'),
      findsOneWidget,
    );
  });

  testWidgets('Bell enables local alerts and sign-out stops them', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('translator/local');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final gateway = _RecordingGateway();
    addTearDown(gateway.close);
    var signedOut = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Recordings(gateway: gateway, signOut: () => signedOut = true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tap(find.byTooltip('Enable push notifications'));
    await tester.pumpAndSettle();
    expect(calls, ['enable']);
    gateway.complete = true;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(calls, ['enable', 'complete']);
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(calls, ['enable', 'complete']);
    await tester.tap(find.byTooltip('Completion history'));
    await tester.pumpAndSettle();
    expect(find.text('Completed recordings'), findsOneWidget);
    await tester.tap(find.text('sample.wav').last);
    await tester.pumpAndSettle();
    expect(find.text('Play audio'), findsOneWidget);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(calls, ['enable', 'complete', 'disable']);
    expect(signedOut, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Shows audio playback for the selected recording', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final gateway = _RecordingGateway();
    addTearDown(gateway.close);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Recordings(gateway: gateway, signOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Play audio'), findsNothing);
    await tester.tap(find.text('sample.wav'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Play audio'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _RecordingGateway extends Gateway {
  _RecordingGateway() : super(Uri.parse('http://127.0.0.1:8000'), 'test');

  bool complete = false;
  @override
  Stream<int> changes() => const Stream.empty();

  static const Job _recording = {
    'id': 'sample',
    'filename': 'sample.wav',
    'shared': true,
    'status': 'queued',
  };

  @override
  Future<List<Job>> list() async => [
    {..._recording, if (complete) 'status': 'complete'},
  ];

  @override
  Future<Job> detail(String id) async => _recording;
}
