import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gateway.dart';
import 'recordings.dart';

void main() => runApp(const AudioTranslatorApp());

final sessionProvider = NotifierProvider<Session, Gateway?>(Session.new);

class Session extends Notifier<Gateway?> {
  @override
  Gateway? build() {
    ref.onDispose(() => _current?.close());
    return null;
  }

  Gateway? _current;
  void connect(Gateway? next) {
    _current?.close();
    state = _current = next;
  }
}

class AudioTranslatorApp extends StatelessWidget {
  const AudioTranslatorApp({super.key});

  @override
  Widget build(BuildContext context) => ProviderScope(
    child: MaterialApp(
      title: 'Audio Translator',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff15665d)),
      ),
      home: const SessionView(),
    ),
  );
}

class SessionView extends ConsumerStatefulWidget {
  const SessionView({super.key});

  @override
  ConsumerState<SessionView> createState() => _SessionViewState();
}

class _SessionViewState extends ConsumerState<SessionView> {
  final _address = TextEditingController();
  final _token = TextEditingController();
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
        ref.read(sessionProvider.notifier).connect(gateway);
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gateway = ref.watch(sessionProvider);
    if (gateway != null) {
      return Recordings(
        gateway: gateway,
        signOut: () {
          ref.read(sessionProvider.notifier).connect(null);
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
