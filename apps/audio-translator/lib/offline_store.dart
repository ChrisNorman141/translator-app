import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';

/// The provisioned high-entropy token unlocks only this origin's data.
/// Neither the bearer token nor the encryption key is persisted.
class OfflineStore {
  OfflineStore._(this.root, this.key);
  final Directory root;
  final SecretKey key;
  final _cipher = AesGcm.with256bits();

  static Future<OfflineStore> open(
    Uri base,
    String token, {
    Directory? parent,
  }) async {
    final directory = parent ?? await getApplicationSupportDirectory();
    final identity = utf8.encode('${base.origin}\u0000$token');
    final root = Directory(
      '${directory.path}/offline-${sha256.convert(identity)}',
    );
    await root.create(recursive: true);
    return OfflineStore._(
      root,
      SecretKey(sha256.convert([1, ...identity]).bytes),
    );
  }

  File file(String name) =>
      File('${root.path}/${sha256.convert(utf8.encode(name))}');
  Future<void> remove(String name) async {
    final target = file(name);
    if (await target.exists()) await target.delete();
  }

  Future<void> write(String name, Object data) =>
      save(name, Stream.value(utf8.encode(jsonEncode(data))));

  Future<dynamic> read(String name) async {
    if (!await file(name).exists()) return null;
    return jsonDecode(await utf8.decoder.bind(bytes(name)).join());
  }

  // Each bounded frame authenticates its position, file and generation. A
  // final empty frame detects truncation, including at a chunk boundary.
  Future<void> save(String name, Stream<List<int>> source) async {
    final target = file(name);
    final nonce = _cipher.newNonce();
    final staging = File('${target.path}.${base64UrlEncode(nonce)}.tmp');
    final sink = await staging.open(mode: FileMode.write);
    var index = 0;
    Future<void> frame(List<int> chunk) async {
      final box = await _cipher.encrypt(
        chunk,
        secretKey: key,
        aad: [...nonce, ...utf8.encode('$name:${index++}')],
      );
      final data = box.concatenation();
      await sink.writeFrom([
        (data.length >> 16) & 255,
        (data.length >> 8) & 255,
        data.length & 255,
      ]);
      await sink.writeFrom(data);
    }

    try {
      try {
        await sink.writeFrom(nonce);
        await for (final part in source) {
          for (var i = 0; i < part.length; i += 65536) {
            await frame(part.sublist(i, min(i + 65536, part.length)));
          }
        }
        await frame([]);
      } finally {
        await sink.close();
      }
      await staging.rename(target.path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  }

  Stream<List<int>> bytes(String name) async* {
    final input = await file(name).open();
    try {
      final nonce = await input.read(12);
      for (var i = 0; ; i++) {
        final size = await input.read(3);
        if (size.length != 3) {
          throw const FormatException('Incomplete offline file');
        }
        final n = (size[0] << 16) + (size[1] << 8) + size[2];
        if (n < 28 || n > 65564) {
          throw const FormatException('Invalid offline file');
        }
        final box = SecretBox.fromConcatenation(
          await input.read(n),
          nonceLength: 12,
          macLength: 16,
        );
        final chunk = await _cipher.decrypt(
          box,
          secretKey: key,
          aad: [...nonce, ...utf8.encode('$name:$i')],
        );
        if (chunk.isEmpty) return;
        yield chunk;
      }
    } finally {
      await input.close();
    }
  }
}
