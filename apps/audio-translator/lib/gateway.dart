import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';

import 'offline_store.dart';

typedef Job = Map<String, dynamic>;

class AccessDenied extends StateError {
  AccessDenied() : super('Access denied. Sign in with a valid token.');
}

class Gateway {
  Gateway(this.base, this.token);
  final Uri base;
  final String token;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5);
  OfflineStore? _store;
  List<Job>? saved;
  String? _lastSnapshot;
  final pending = <Job>[];
  final history = <String>[];
  final _downloaded = <String>{};
  bool offline = false;
  bool closed = false;

  Future<void> open({Directory? parent}) async {
    final store = _store = await OfflineStore.open(base, token, parent: parent);
    final snapshot = await store.read('snapshot');
    if (snapshot != null) {
      _lastSnapshot = jsonEncode(snapshot);
      saved = (snapshot['jobs'] as List).cast<Job>();
      history.addAll((snapshot['history'] as List).cast<String>());
    }
    pending.addAll(((await store.read('pending') as List?) ?? []).cast<Job>());
    if (saved == null) {
      await remember(await list());
    } else {
      offline = true;
    }
  }

  Future<void> remember(List<Job> jobs) async {
    final old = saved ?? [];
    final ids = jobs.map((job) => job['id']).toSet();
    _downloaded.removeWhere((id) => !ids.contains(id));
    history.removeWhere((id) => !ids.contains(id));
    final next = {'jobs': jobs, 'history': history};
    final encoded = jsonEncode(next);
    if (_lastSnapshot != encoded) {
      await _store?.write('snapshot', next);
      _lastSnapshot = encoded;
    }
    saved = jobs;
    for (final job in old.where((job) => !ids.contains(job['id']))) {
      await _store?.remove('audio:${job["id"]}');
      await _store?.remove('detail:${job["id"]}');
    }
  }

  Future<HttpClientResponse> _send(
    String method,
    String path, {
    Job? upload,
  }) async {
    final target = base
        .resolve(path)
        .replace(
          queryParameters: upload == null
              ? null
              : {
                  'filename': upload['filename'] as String,
                  'upload_id': upload['id'] as String,
                },
        );
    final request = await _client.openUrl(method, target);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (upload != null) {
      request.headers.contentType = ContentType.binary;
      request.contentLength = upload['size'] as int;
      try {
        await request
            .addStream(_store!.bytes('upload:${upload["id"]}'))
            .timeout(const Duration(minutes: 2));
      } catch (_) {
        request.abort();
        rethrow;
      }
    }
    final response = await request.close().timeout(
      Duration(seconds: upload == null ? 12 : 120),
      onTimeout: () {
        request.abort();
        throw TimeoutException('Gateway timeout');
      },
    );
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw AccessDenied();
    }
    return response;
  }

  Future<dynamic> _json(HttpClientResponse response) async {
    final body = await response
        .timeout(const Duration(seconds: 15))
        .transform(utf8.decoder)
        .join();
    final data = body.isEmpty ? null : jsonDecode(body);
    if (response.statusCode >= 300) {
      final detail = data is Map ? data['detail'] : null;
      throw StateError(
        detail is String ? detail : 'Request failed (${response.statusCode})',
      );
    }
    return data;
  }

  Stream<int> changes() async* {
    var revision = 0;
    while (!closed) {
      try {
        final response = await _send('GET', '/events');
        if (response.statusCode != 200) {
          await response.drain<void>();
        } else {
          await for (final line
              in response
                  .timeout(const Duration(seconds: 45))
                  .transform(utf8.decoder)
                  .transform(const LineSplitter())) {
            if (line == 'data: refresh') yield ++revision;
          }
        }
      } on AccessDenied {
        rethrow;
      } catch (_) {
        // A reconnect always triggers reconciliation, even after missed events.
      }
      if (!closed) await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  Future<List<Job>> list() async {
    final jobs = await _json(await _send('GET', '/jobs')) as List;
    offline = false;
    return jobs.cast<Job>();
  }

  Future<Job?> cachedDetail(String id) async =>
      await _store?.read('detail:$id') as Job?;

  Future<void> saveResult(String id) async {
    if (!_downloaded.contains(id)) {
      final job = await detail(id);
      if (job['status'] == 'complete') _downloaded.add(id);
    }
  }

  Future<Job> detail(String id) async {
    final cached = await cachedDetail(id);
    if (cached != null && (offline || cached['status'] == 'complete')) {
      return cached;
    }
    if (offline) {
      throw StateError('Reconnect to the Nano to download this result.');
    }
    final job = await _json(await _send('GET', '/jobs/$id')) as Job;
    await _store?.write('detail:$id', job);
    return job;
  }

  Future<void> downloadAudio(String id, File destination) async {
    final store = _store!;
    final name = 'audio:$id';
    if (!await store.file(name).exists()) {
      if (offline) {
        throw StateError(
          'Reconnect to download this audio for the first time.',
        );
      }
      final response = await _send('GET', '/jobs/$id/audio');
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw StateError('Recording audio is unavailable.');
      }
      await store.save(name, response.timeout(const Duration(seconds: 30)));
    }
    await store.bytes(name).pipe(destination.openWrite());
  }

  Future<void> upload(XFile file) async {
    final filename = file.name.replaceAll(r'\', '/').split('/').last;
    final header = await file.openRead(0, 12).expand((b) => b).toList();
    if (!filename.toLowerCase().endsWith('.wav') ||
        header.length != 12 ||
        ![
          'RIFF',
          'RF64',
        ].contains(ascii.decode(header.take(4).toList(), allowInvalid: true)) ||
        ascii.decode(header.skip(8).toList(), allowInvalid: true) != 'WAVE') {
      throw StateError('Choose a valid WAV file.');
    }
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _store!.save('upload:$id', file.openRead());
    pending.add({'id': id, 'filename': filename, 'size': await file.length()});
    await _persistQueue();
  }

  Future<void> _writing = Future.value();
  Future<void> _persistQueue() {
    return _writing = _writing
        .catchError((_) {})
        .then((_) => _store!.write('pending', pending));
  }

  Future<void> discard(Job item) async {
    pending.remove(item);
    await _persistQueue();
    await _store!.remove('upload:${item["id"]}');
  }

  Future<void> flush() async {
    for (final item in pending.toList()) {
      if (closed) return;
      await _json(await _send('POST', '/jobs', upload: item));
      await discard(item);
    }
  }

  Future<void> delete(String id) async {
    await _json(await _send('DELETE', '/jobs/$id'));
  }

  void close() {
    closed = true;
    _client.close(force: true);
  }
}
