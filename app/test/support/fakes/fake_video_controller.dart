import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// A player that never reaches the platform: it "loads" a 16:9 clip of
/// [length] and keeps play state, volume and looping in its value.
class FakeVideoController extends VideoPlayerController {
  FakeVideoController(
    super.url, {
    this.length = const Duration(seconds: 12),
    this.fails = false,
    this.loaded,
  }) : super.networkUrl();

  final Duration length;

  /// [initialize] throws, as a clip the device cannot load.
  final bool fails;

  /// When set, [initialize] waits for it, as a clip still on its way.
  final Future<void>? loaded;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    await loaded;
    if (fails) throw StateError('cannot load');
    value = value.copyWith(
      isInitialized: true,
      duration: length,
      size: const Size(1920, 1080),
    );
  }

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);

  @override
  Future<void> setLooping(bool looping) async =>
      value = value.copyWith(isLooping: looping);

  @override
  Future<void> setVolume(double volume) async =>
      value = value.copyWith(volume: volume);

  @override
  Future<void> seekTo(Duration position) async =>
      value = value.copyWith(position: position);

  @override
  Future<void> setPlaybackSpeed(double speed) async =>
      value = value.copyWith(playbackSpeed: speed);

  @override
  Future<Duration?> get position async => value.position;

  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}
