import 'package:audio_translator/main.dart';
import 'package:flutter/material.dart';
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
}
