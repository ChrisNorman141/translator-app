import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

typedef Job = Map<String, dynamic>;

class Gateway {
  Gateway(this.base, this.token);

  final Uri base;
  final String token;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);

  Future<HttpClientResponse> _send(
    String method,
    String path, {
    XFile? file,
    Job? body,
  }) async {
    final target = base
        .resolve(path)
        .replace(
          queryParameters: file == null ? null : {'filename': file.name},
        );
    final request = await _client.openUrl(method, target);
    // Keep authenticated requests on the configured gateway origin.
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(body)));
    }
    if (file != null) {
      // Stream the selected file so upload memory use stays independent of its size.
      request.contentLength = await file.length();
      request.headers.contentType = ContentType.binary;
      await request.addStream(file.openRead());
    }
    return request.close().timeout(
      const Duration(minutes: 2),
      onTimeout: () {
        request.abort();
        throw StateError('The server took too long to respond.');
      },
    );
  }

  Future<dynamic> _request(String method, String path, {XFile? file}) async {
    return _readJson(await _send(method, path, file: file));
  }

  Future<dynamic> _readJson(HttpClientResponse response) async {
    final body = await response.transform(utf8.decoder).join();
    final data = body.isEmpty ? null : jsonDecode(body);
    if (response.statusCode >= 300) {
      final detail = data is Map ? data['detail'] : null;
      throw StateError(
        detail is String ? detail : 'Request failed (${response.statusCode})',
      );
    }
    return data;
  }

  Future<void> register(String endpoint, bool enabled) async {
    await _readJson(
      await _send(
        'PUT',
        '/device',
        body: {
          'platform': Platform.isWindows ? 'wns' : 'fcm',
          'endpoint': endpoint,
          'enabled': enabled,
        },
      ),
    );
  }

  Future<List<Job>> list() async =>
      (await _request('GET', '/jobs') as List).cast<Job>();
  Future<Job> detail(String id) async =>
      await _request('GET', '/jobs/$id') as Job;
  Future<void> downloadAudio(String id, File destination) async {
    final response = await _send('GET', '/jobs/$id/audio');
    if (response.statusCode >= 300) {
      if (response.headers.contentType?.mimeType == 'application/json') {
        await _readJson(response);
      } else {
        await response.drain<void>();
      }
      throw StateError('Recording audio is unavailable.');
    }
    // Bound an idle download even after the server has sent its headers.
    await response
        .timeout(const Duration(seconds: 30))
        .pipe(destination.openWrite());
  }

  Future<void> upload(XFile file) async =>
      _request('POST', '/jobs', file: file);
  Future<void> delete(String id) async => _request('DELETE', '/jobs/$id');
  void close() => _client.close(force: true);
}
