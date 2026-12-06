import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'gateway.dart';

class RecordingPlayer extends StatefulWidget {
  const RecordingPlayer({
    super.key,
    required this.gateway,
    required this.jobId,
  });

  final Gateway gateway;
  final String jobId;

  @override
  State<RecordingPlayer> createState() => _RecordingPlayerState();
}

class _RecordingPlayerState extends State<RecordingPlayer> {
  AudioPlayer? _player;
  Directory? _directory;
  Future<void>? _pending;
  bool _ready = false;
  String? _error;

  Future<void> _toggle() async {
    setState(() {
      _error = null;
      _pending = _togglePlayback();
    });
    try {
      await _pending;
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is StateError
              ? error.message
              : 'Could not play this recording.';
        });
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  Future<void> _togglePlayback() async {
    final player = _player ??= AudioPlayer();
    if (player.state == PlayerState.playing) {
      await player.pause();
      return;
    }
    if (!_ready) {
      // Download only on playback and keep the file in this panel's temporary
      // directory so closing the panel can release the private recording.
      final cache = await getTemporaryDirectory();
      final directory = _directory ??= await cache.createTemp('recording_');
      final file = File.fromUri(directory.uri.resolve('audio.wav'));
      await widget.gateway.downloadAudio(widget.jobId, file);
      if (!mounted) return;
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(DeviceFileSource(file.path));
      _ready = true;
    } else if (player.state == PlayerState.completed) {
      await player.seek(Duration.zero);
    }
    if (mounted) await player.resume();
  }

  Future<void> _close() async {
    try {
      // Wait for an in-flight download before disposing the player or its file.
      await _pending;
    } catch (_) {
      // The panel is gone. Clean up even if its last operation failed.
    }
    try {
      await _player?.dispose();
    } finally {
      final directory = _directory;
      if (directory != null) {
        try {
          await directory.delete(recursive: true);
        } on FileSystemException {
          // The system can reclaim files in the temporary directory.
        }
      }
    }
  }

  @override
  void dispose() {
    unawaited(_close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlayerState>(
      stream: _player?.onPlayerStateChanged,
      initialData: _player?.state,
      builder: (context, snapshot) {
        final playing = snapshot.data == PlayerState.playing;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FilledButton.tonalIcon(
              onPressed: _pending == null ? _toggle : null,
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
              label: Text(
                _pending != null && !_ready
                    ? 'Loading audio…'
                    : playing
                    ? 'Pause audio'
                    : 'Play audio',
              ),
            ),
            if (_error case final message?)
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        );
      },
    );
  }
}
