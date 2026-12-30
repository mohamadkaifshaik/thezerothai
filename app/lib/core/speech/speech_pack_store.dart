import 'speech_packs.dart';

/// Where the packs are kept on this device, unzipped and ready to load. They
/// are no account's data: a sign-out leaves them.
abstract interface class SpeechPackStore {
  /// What is here: the pack's key and the bytes it takes.
  Future<Map<String, int>> installed();

  /// Unzips [gzipped] and keeps it as [pack]: all of it, or nothing when the
  /// stream or the writing fails. Throws [SpeechPackProblem.noSpace] when the
  /// device is full.
  Future<void> write(SpeechPack pack, Stream<List<int>> gzipped);

  /// Where the engine finds [pack] (a path; in a browser the name of a file of
  /// its own), or null when it is not here.
  Future<String?> locate(SpeechPack pack);

  /// Deletes what is kept under [key]; nothing when there is nothing.
  Future<void> delete(String key);
}

enum SpeechPackProblem {
  /// No connection, or it broke, or the server had no answer.
  offline,

  /// The bytes are not those of the pack.
  damaged,

  /// The device is full.
  noSpace,

  /// The person stopped it.
  stopped,
}

class SpeechPackException implements Exception {
  const SpeechPackException(this.problem);
  final SpeechPackProblem problem;

  @override
  String toString() => 'SpeechPackException(${problem.name})';
}
