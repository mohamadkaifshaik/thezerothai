import 'speech_pack_store.dart';
import 'speech_packs.dart';

/// Comes with the browser's engine.
SpeechPackStore createPlatformSpeechPackStore() => const _NoStore();

class _NoStore implements SpeechPackStore {
  const _NoStore();

  @override
  Future<Map<String, int>> installed() async => const {};

  @override
  Future<String?> locate(SpeechPack pack) async => null;

  @override
  Future<void> delete(String key) async {}

  @override
  Future<void> write(SpeechPack pack, Stream<List<int>> gzipped) =>
      throw const SpeechPackException(SpeechPackProblem.noSpace);
}
