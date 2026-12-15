import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gateway.dart';

class Alerts {
  Alerts(this.gateway);
  final Gateway gateway;
  static const _channel = MethodChannel('translator/local');
  String get _key =>
      'local.${gateway.base.origin}.${sha256.convert(utf8.encode(gateway.token))}';

  Future<bool> restore(void Function(String) open) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') open(call.arguments as String);
    });
    if ((await SharedPreferences.getInstance()).getBool(_key) != true) {
      return false;
    }
    await update(true);
    final initial = await _channel.invokeMethod<String>('initial');
    if (initial != null) open(initial);
    return true;
  }

  void dispose() => _channel.setMethodCallHandler(null);

  Future<void> update(bool enabled) async {
    try {
      await _channel.invokeMethod<void>(enabled ? 'enable' : 'disable');
      await (await SharedPreferences.getInstance()).setBool(_key, enabled);
    } on PlatformException catch (error) {
      throw StateError(error.message ?? 'Notifications unavailable.');
    }
  }

  Future<void> complete(String id) =>
      _channel.invokeMethod<void>('complete', id);
}
