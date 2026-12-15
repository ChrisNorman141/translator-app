import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alerts.dart';
import 'gateway.dart';
import 'recording_player.dart';

final changesProvider = StreamProvider.autoDispose.family<int, Gateway>(
  (ref, gateway) => gateway.changes(),
);

class Recordings extends ConsumerStatefulWidget {
  const Recordings({super.key, required this.gateway, required this.signOut});

  final Gateway gateway;
  final VoidCallback signOut;

  @override
  ConsumerState<Recordings> createState() => _RecordingsState();
}

class _RecordingsState extends ConsumerState<Recordings> {
  late final Alerts _alerts = Alerts(widget.gateway);
  bool _enabled = false;
  bool _registering = true;
  String? _pendingOpen;
  bool _refreshAgain = false;

  Future<void> _restoreAlerts() async {
    try {
      _enabled = await _alerts.restore((id) {
        _pendingOpen = id;
        if (mounted) _openPending();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not restore local notifications.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _registering = false);
        await _refresh();
      }
    }
  }

  List<Job> _jobs = [];
  Job? _detail;
  String? _selected;
  String? _error;
  bool _shared = true;
  bool _busy = false;
  bool _refreshing = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    final gateway = widget.gateway;
    _jobs = gateway.saved ?? [];
    _shared =
        gateway.pending.isEmpty && !_jobs.any((job) => job['shared'] == false);
    ref.listenManual(changesProvider(gateway), (_, next) {
      next.whenData((_) => _refresh());
    });
    unawaited(_restoreAlerts());
    // Periodic reconciliation covers deletions and older gateways without SSE.
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer.cancel();
    _alerts.dispose();
    super.dispose();
  }

  String _message(Object error) => error is StateError
      ? error.message
      : 'Could not reach the Nano. Saved results are available offline.';

  void _openPending() {
    if (_pendingOpen == null) return;
    for (final job in _jobs) {
      if (job['id'] == _pendingOpen) {
        _pendingOpen = null;
        _select(job);
        return;
      }
    }
  }

  void _select(Job job) {
    final id = job['id'] as String;
    setState(() {
      _selected = id;
      _shared = job['shared'] as bool;
      _detail = job;
    });
    unawaited(_act(() => _loadDetail(id)));
  }

  Future<void> _refresh() async {
    if (!mounted || _registering) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    setState(() => _refreshing = true);
    final gateway = widget.gateway;
    try {
      final jobs = await gateway.list();
      if (!mounted) return;
      final previous = gateway.saved;
      final complete = (previous ?? [])
          .where((j) => j['status'] == 'complete')
          .map((j) => j['id'])
          .toSet();
      final arrived = jobs
          .where(
            (job) =>
                previous != null &&
                job['status'] == 'complete' &&
                !complete.contains(job['id']),
          )
          .toList();
      gateway.history.insertAll(
        0,
        arrived
            .map<String>((j) => j['id'] as String)
            .where((id) => !gateway.history.contains(id))
            .toList(),
      );
      await gateway.remember(jobs);
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
        _error = null;
        if (_selected != null && !jobs.any((job) => job['id'] == _selected)) {
          _selected = null;
          _detail = null;
        }
      });
      _openPending();
      if (_enabled) {
        for (final job in arrived) {
          if (!mounted || !_enabled) break;
          try {
            await _alerts.complete(job['id'] as String);
          } catch (_) {
            if (mounted) {
              setState(() => _error = 'Check local notification permissions.');
            }
          }
        }
      }
      final selected = _selected;
      if (selected != null) await _loadDetail(selected);
      for (final job in jobs.where((j) => j['status'] == 'complete')) {
        if (!mounted) return;
        final id = job['id'] as String;
        await gateway.saveResult(id);
      }
      if (mounted && gateway.pending.isNotEmpty) {
        await gateway.flush();
        _refreshAgain = true;
      }
    } on AccessDenied {
      if (mounted) await _signOut();
    } catch (error) {
      if (mounted) {
        setState(() {
          gateway.offline = true;
          _error = _message(error);
        });
      }
    } finally {
      _refreshing = false;
      if (mounted) {
        setState(() {});
        if (_refreshAgain) {
          _refreshAgain = false;
          unawaited(_refresh());
        }
      }
    }
  }

  Future<void> _signOut() async {
    _enabled = false;
    try {
      await _alerts.update(false);
    } finally {
      if (mounted) widget.signOut();
    }
  }

  Future<void> _history() async {
    final byId = {for (final job in _jobs) job['id']: job};
    final items = widget.gateway.history
        .map((id) => byId[id])
        .whereType<Job>()
        .toList();
    final job = await showModalBottomSheet<Job>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Completed recordings')),
            if (items.isEmpty)
              const ListTile(
                title: Text('No new completions since your first sync.'),
              ),
            for (final item in items)
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(item['filename'] as String),
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (mounted && job != null) _select(job);
  }

  Future<void> _loadDetail(String id) async {
    final detail = await widget.gateway.detail(id);
    // The user may have changed selections while this request was in flight.
    if (mounted && _selected == id) setState(() => _detail = detail);
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() => _act(() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'WAV audio', extensions: ['wav']),
      ],
    );
    if (file == null || !mounted) return;
    await widget.gateway.upload(file);
    if (!mounted) return;
    setState(() {
      _shared = false;
      _selected = null;
      _detail = null;
    });
    await _refresh();
  });

  Future<void> _delete(Job job) => _act(() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          job['shared'] == true ? 'Delete shared result?' : 'Delete recording?',
        ),
        content: Text(
          job['shared'] == true
              ? 'This removes the result for everyone. The WAV stays on FTP and will be processed again if it is still there.'
              : 'This removes your recording and its results.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.gateway.delete(job['id'] as String);
    if (!mounted) return;
    setState(() {
      _selected = null;
      _detail = null;
    });
    await _refresh();
  });

  Widget _collection() {
    final visible = _jobs.where((job) => job['shared'] == _shared).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Shared FTP')),
              ButtonSegment(value: false, label: Text('My uploads')),
            ],
            selected: {_shared},
            onSelectionChanged: (value) => setState(() {
              _shared = value.single;
              _selected = null;
              _detail = null;
            }),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    _shared ? 'No shared recordings yet.' : 'No uploads yet.',
                  ),
                )
              : ListView.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final job = visible[index];
                    return ListTile(
                      leading: const Icon(Icons.graphic_eq),
                      title: Text(job['filename'] as String),
                      subtitle: Text(_status(job)),
                      selected: job['id'] == _selected,
                      onTap: () => _select(job),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _result() {
    final job = _detail;
    if (job == null) {
      return Center(
        child: _selected == null
            ? const Text('Select a recording to view its result.')
            : const CircularProgressIndicator(),
      );
    }
    final simplified = job['simplified_text'] as String?;
    final original = job['original_text'] as String?;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          job['filename'] as String,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          '${job['shared'] == true ? 'Shared FTP' : 'Private'} · ${_status(job)}',
        ),
        const SizedBox(height: 12),
        RecordingPlayer(
          key: ValueKey(job['id']),
          gateway: widget.gateway,
          jobId: job['id'] as String,
        ),
        if (job['error'] != null) Text(job['error'] as String),
        if (simplified != null) ...[
          const SizedBox(height: 24),
          Text('Simplified', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text.rich(_highlight(simplified, (job['highlights'] as List?) ?? [])),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: _colours.entries
                .map(
                  (item) => Chip(
                    label: Text(_label(item.key)),
                    backgroundColor: item.value,
                    labelStyle: const TextStyle(color: Colors.black),
                  ),
                )
                .toList(),
          ),
        ],
        if (original != null) ...[
          const SizedBox(height: 24),
          Text(
            'Original transcript',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          SelectableText(original),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _busy || widget.gateway.offline
                ? null
                : () => _delete(job),
            icon: const Icon(Icons.delete_outline),
            label: Text(
              job['shared'] == true
                  ? 'Delete shared result'
                  : 'Delete recording',
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 760;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Recordings'),
          leading: !wide && _selected != null
              ? BackButton(
                  onPressed: () => setState(() {
                    _selected = null;
                    _detail = null;
                  }),
                )
              : null,
          actions: [
            IconButton(
              tooltip: 'Choose WAV',
              onPressed: _busy ? null : _upload,
              icon: const Icon(Icons.upload_file),
            ),
            IconButton(
              tooltip: _enabled
                  ? 'Disable push notifications'
                  : 'Enable push notifications',
              onPressed: _busy || _registering
                  ? null
                  : () => _act(() async {
                      await _alerts.update(!_enabled);
                      if (mounted) setState(() => _enabled = !_enabled);
                    }),
              icon: Icon(
                _enabled
                    ? Icons.notifications_active
                    : Icons.notifications_none,
              ),
            ),
            IconButton(
              tooltip: 'Completion history',
              onPressed: _busy ? null : _history,
              icon: const Icon(Icons.history),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: _busy || _registering ? null : _signOut,
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (widget.gateway.offline && _error == null)
              const ListTile(
                leading: Icon(Icons.cloud_off),
                title: Text('Showing saved recordings while connecting'),
              ),
            if (widget.gateway.pending.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.upload_file),
                title: Text(
                  '${widget.gateway.pending.length} waiting to upload',
                ),
                subtitle: Text(
                  widget.gateway.pending.first['filename'] as String,
                ),
                trailing: IconButton(
                  tooltip: 'Cancel pending upload',
                  onPressed: _refreshing || _busy
                      ? null
                      : () => _act(
                          () => widget.gateway.discard(
                            widget.gateway.pending.first,
                          ),
                        ),
                  icon: const Icon(Icons.cancel_outlined),
                ),
              ),
            if (_error != null)
              ListTile(
                leading: const Icon(Icons.cloud_off),
                title: Text(_error!),
                trailing: TextButton(
                  onPressed: _refresh,
                  child: const Text('Retry'),
                ),
              ),
            Expanded(
              child: wide
                  ? Row(
                      children: [
                        SizedBox(width: 310, child: _collection()),
                        const VerticalDivider(width: 1),
                        Expanded(child: _result()),
                      ],
                    )
                  : _selected == null
                  ? _collection()
                  : _result(),
            ),
          ],
        ),
      );
    },
  );
}

String _status(Job job) => switch (job['status']) {
  'queued' => 'Queued',
  'transcribing' => 'Transcribing',
  'simplifying' => 'Simplifying',
  'complete' => 'Complete',
  'failed' => 'Failed',
  _ => 'Pending',
};

const _colours = {
  'nouns': Color(0xffc3e5ff),
  'adjectives': Color(0xffffd5e6),
  'adverbs': Color(0xffd8ebbd),
};

String _label(String kind) => switch (kind) {
  'nouns' => 'Noun',
  'adjectives' => 'Adjective',
  _ => 'Adverb',
};

TextSpan _highlight(String text, List<dynamic> highlights) {
  final spans = <InlineSpan>[];
  var last = 0;
  for (final item in highlights) {
    final start = item['start'] as int;
    final end = item['end'] as int;
    final kind = item['kind'] as String;
    final colour = _colours[kind];
    // Skip unknown or invalid spans so a bad annotation leaves the text readable.
    if (colour == null || start < last || end > text.length || end <= start) {
      continue;
    }
    spans.add(TextSpan(text: text.substring(last, start)));
    final word = text.substring(start, end);
    spans.add(
      TextSpan(
        text: word,
        semanticsLabel: '$word, ${_label(kind)}',
        style: TextStyle(
          backgroundColor: colour,
          color: Colors.black,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    last = end;
  }
  spans.add(TextSpan(text: text.substring(last)));
  return TextSpan(children: spans);
}
