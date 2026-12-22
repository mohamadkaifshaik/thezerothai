import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, kIsWeb;

import '../../domain/voice_messages.dart';
import 'blob_url.dart';

/// [VoicePlayer] over the `audioplayers` package, from memory: the opened
/// sound is never written to disk.
class DeviceVoicePlayer implements VoicePlayer {
  DeviceVoicePlayer({AudioPlayer Function()? create})
    : _create = create ?? AudioPlayer.new;

  final AudioPlayer Function() _create;
  AudioPlayer? _player;
  final _state = ValueNotifier(const VoicePlayback());
  final _subscriptions = <StreamSubscription<void>>[];
  String? _blob;

  @override
  ValueListenable<VoicePlayback> get state => _state;

  @override
  Future<void> play(
    String id,
    Uint8List bytes,
    String mimeType, {
    Duration? from,
  }) async {
    final loaded = _player;
    if (loaded != null && _state.value.id == id) {
      if (from != null) {
        _state.value = VoicePlayback(id: id, playing: true, position: from);
        await loaded.seek(from);
      }
      await loaded.resume();
      _state.value = VoicePlayback(
        id: id,
        playing: true,
        position: _state.value.position,
      );
      return;
    }
    await stop();
    final player = _player = _create();
    _state.value = VoicePlayback(
      id: id,
      playing: true,
      position: from ?? Duration.zero,
    );
    bool current() => identical(_player, player);
    _subscriptions
      ..add(
        player.onPositionChanged.listen((position) {
          final now = _state.value;
          if (!current() || !now.playing) return;
          _state.value = VoicePlayback(
            id: id,
            playing: true,
            position: position,
          );
        }),
      )
      ..add(
        player.onPlayerComplete.listen((_) {
          if (current()) unawaited(stop());
        }),
      );
    try {
      final Source source;
      if (kIsWeb) {
        // The page's rules allow sound from a blob, not from a data address.
        source = UrlSource(
          _blob = makeBlobUrl(bytes, mimeType),
          mimeType: mimeType,
        );
      } else {
        source = BytesSource(bytes, mimeType: mimeType);
      }
      await player.play(source, position: from);
    } on Object {
      if (current()) await stop();
      rethrow;
    }
  }

  @override
  Future<void> pause() async {
    final now = _state.value;
    if (!now.playing) return;
    _state.value = VoicePlayback(id: now.id, position: now.position);
    await _player?.pause();
  }

  @override
  Future<void> stop() async {
    final player = _player;
    _player = null;
    _state.value = const VoicePlayback();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    final blob = _blob;
    _blob = null;
    try {
      await player?.dispose();
    } on Object {
      // Gone either way.
    }
    if (blob != null) dropBlobUrl(blob);
  }
}
