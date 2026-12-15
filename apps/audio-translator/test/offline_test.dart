import 'dart:convert';
import 'dart:io';

import 'package:audio_translator/gateway.dart';
import 'package:audio_translator/offline_store.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  setUp(
    () async => root = await Directory.systemTemp.createTemp('offline-test'),
  );
  tearDown(() async => root.delete(recursive: true));

  test('LAN stream authenticates and ignores heartbeats', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final gateway = Gateway(
      Uri.parse('http://127.0.0.1:${server.port}'),
      'alice',
    );
    addTearDown(() => server.close(force: true));
    addTearDown(gateway.close);
    server.listen((request) async {
      expect(request.uri.path, '/events');
      expect(request.headers.value('authorization'), 'Bearer alice');
      request.response.write(
        'data: refresh\n\n: keepalive\n\ndata: refresh\n\n',
      );
      await request.response.close();
    });
    expect(
      await gateway
          .changes()
          .take(2)
          .toList()
          .timeout(const Duration(seconds: 5)),
      [1, 2],
    );
  });

  test('encrypted files isolate accounts and reject truncation', () async {
    final uri = Uri.parse('https://nano.local');
    final store = await OfflineStore.open(uri, 'one', parent: root);
    final other = await OfflineStore.open(uri, 'two', parent: root);
    await store.write('result', {'text': 'confidential transcript'});
    expect(await other.read('result'), isNull);
    final file = store.file('result');
    final data = await file.readAsBytes();
    expect(latin1.decode(data), isNot(contains('confidential')));
    await file.writeAsBytes(data.sublist(0, data.length - 31));
    await expectLater(store.read('result'), throwsFormatException);
  });

  test('saved results, audio, history and pending WAV survive restart without a server', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final uri = Uri.parse('http://127.0.0.1:${server.port}');
    final wav = [...ascii.encode('RIFF0000WAVE'), ...List.filled(70000, 1)];
    final job = {
      'id': 'sample',
      'status': 'complete',
      'filename': 'sample.wav',
      'shared': false,
    };
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path.endsWith('audio')) {
        response.add(wav);
      } else {
        response.write(
          jsonEncode(
            request.uri.path == '/jobs'
                ? [job]
                : {...job, 'original_text': 'hello'},
          ),
        );
      }
      await response.close();
    });
    final first = Gateway(uri, 'alice');
    await first.open(parent: root);
    await first.detail('sample');
    await first.downloadAudio('sample', File('${root.path}/played.wav'));
    first.history.add('sample');
    await first.remember(first.saved!);
    first.close();
    await server.close(force: true);
    final second = Gateway(uri, 'alice');
    await second.open(parent: root);
    expect(second.offline, isTrue);
    expect(second.history, ['sample']);
    expect((await second.detail('sample'))['original_text'], 'hello');
    final audio = File('${root.path}/replayed.wav');
    await second.downloadAudio('sample', audio);
    expect(await audio.readAsBytes(), wav);
    await second.upload(XFile(audio.path));
    second.close();
    final third = Gateway(uri, 'alice');
    addTearDown(third.close);
    await third.open(parent: root);
    expect(third.pending.single['filename'], 'replayed.wav');
    final retry = await HttpServer.bind(InternetAddress.loopbackIPv4, uri.port);
    addTearDown(() => retry.close(force: true));
    final uploads = <String>[];
    retry.listen((request) async {
      uploads.add(request.uri.queryParameters['upload_id']!);
      expect(await request.expand((chunk) => chunk).toList(), wav);
      request.response.statusCode = uploads.length == 1 ? 503 : 201;
      request.response.write('{}');
      await request.response.close();
    });
    await expectLater(third.flush(), throwsStateError);
    expect(third.pending, hasLength(1));
    await third.flush();
    expect(uploads.first, uploads.last);
    expect(third.pending, isEmpty);
  });
}
