import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gateway.dart';

class Alerts {
  Alerts(this.gateway);
  final Gateway gateway;
  static const _channel = MethodChannel('translator/push');
  String get _key =>
      'push.${gateway.base.origin}.${sha256.convert(utf8.encode(gateway.token))}';

  Future<bool> restore() async {
    if ((await SharedPreferences.getInstance()).getString(_key) == null) {
      return false;
    }
    await update(true);
    return true;
  }

  Future<void> update(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getString(_key);
    if (!enabled) {
      if (previous != null) await gateway.register(previous, false);
      await prefs.remove(_key);
      return;
    }
    final String? endpoint;
    try {
      endpoint = await _channel.invokeMethod<String>('endpoint');
    } on PlatformException catch (error) {
      throw StateError(error.message ?? 'Notifications unavailable.');
    }
    if (endpoint == null) throw StateError('Notifications unavailable.');
    if (previous != null && previous != endpoint) {
      await gateway.register(previous, false);
    }
    await gateway.register(endpoint, true);
    await prefs.setString(_key, endpoint);
  }
}
