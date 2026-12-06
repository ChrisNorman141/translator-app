import 'package:flutter/material.dart';

import 'gateway.dart';
import 'recordings.dart';

void main() => runApp(const AudioTranslatorApp());

class AudioTranslatorApp extends StatelessWidget {
  const AudioTranslatorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Audio Translator',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff15665d)),
    ),
    home: const SessionView(),
  );
}

class SessionView extends StatefulWidget {
  const SessionView({super.key});

  @override
  State<SessionView> createState() => _SessionViewState();
}

class _SessionViewState extends State<SessionView> {
  final _address = TextEditingController();
  final _token = TextEditingController();
  Gateway? _gateway;
  String? _error;
  bool _connecting = false;

  Future<void> _connect() async {
    if (_connecting) return;
    final address = Uri.tryParse(_address.text.trim());
    final token = _token.text.trim();
    // Loopback HTTP supports the local Compose stack. Remote connections use
    // HTTPS because the same bearer token is sent with each gateway request.
    final loopback = const [
      'localhost',
      '127.0.0.1',
      '::1',
    ].contains(address?.host);
    if (address == null ||
        address.host.isEmpty ||
        address.userInfo.isNotEmpty ||
        (address.scheme != 'https' &&
            !(loopback && address.scheme == 'http')) ||
        token.isEmpty) {
      setState(
        () => _error = 'Enter an HTTPS server address and an access token.',
      );
      return;
    }
    setState(() {
      _connecting = true;
      _error = null;
    });
    final gateway = Gateway(address, token);
    try {
      // The collection request validates both the connection and account before
      // transitioning to a screen that depends on authenticated API calls.
      await gateway.list();
      if (mounted) {
        setState(() => _gateway = gateway);
        _token.clear();
      } else {
        gateway.close();
      }
    } catch (_) {
      gateway.close();
      if (mounted) {
        setState(
          () => _error =
              'Sign-in failed. Check the server address and access token.',
        );
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    _gateway?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gateway = _gateway;
    if (gateway != null) {
      return Recordings(
        gateway: gateway,
        signOut: () {
          gateway.close();
          setState(() => _gateway = null);
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Audio Translator')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            width: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sign in',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _address,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server address',
                    hintText: 'https://nano.example',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _token,
                  obscureText: true,
                  onSubmitted: (_) => _connect(),
                  decoration: const InputDecoration(labelText: 'Access token'),
                ),
                const SizedBox(height: 20),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: _connecting ? null : _connect,
                  child: Text(_connecting ? 'Connecting…' : 'Connect'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
