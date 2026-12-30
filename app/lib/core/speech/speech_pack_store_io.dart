import 'dart:io';

import 'speech_pack_store.dart';
import 'speech_packs.dart';

/// [SpeechPackStore] as files in a folder of the app.
class FileSpeechPackStore implements SpeechPackStore {
  /// [folder]: not a cache folder, which the system empties when it likes.
  /// [write]: how bytes get into a file; tests pass one that fails.
  FileSpeechPackStore(
    this._folder, {
    Future<void> Function(File file, Stream<List<int>> bytes) write =
        _writeFile,
  }) : _writeTo = write;

  final Future<Directory> Function() _folder;
  final Future<void> Function(File file, Stream<List<int>> bytes) _writeTo;

  static const _unfinished = '.part';
  static const _errnoNoSpace = 28;

  final _writing = <String>{};

  static Future<void> _writeFile(File file, Stream<List<int>> bytes) =>
      bytes.cast<List<int>>().pipe(file.openWrite());

  @override
  Future<Map<String, int>> installed() async {
    final folder = await _folder();
    final found = <String, int>{};
    if (!await folder.exists()) return found;
    await for (final entry in folder.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (!name.endsWith(_unfinished)) {
        found[name] = await entry.length();
      } else if (!_writing.contains(name)) {
        // The app was killed in the middle of it.
        await entry.delete();
      }
    }
    return found;
  }

  @override
  Future<void> write(SpeechPack pack, Stream<List<int>> gzipped) async {
    final folder = await (await _folder()).create(recursive: true);
    final name = '${pack.key}$_unfinished';
    final part = File('${folder.path}/$name');
    _writing.add(name);
    try {
      await _writeTo(part, gzipped.transform(gzip.decoder));
      await part.rename('${folder.path}/${pack.key}');
    } on Object catch (e) {
      if (await part.exists()) await part.delete();
      if (e is FileSystemException && e.osError?.errorCode == _errnoNoSpace) {
        throw const SpeechPackException(SpeechPackProblem.noSpace);
      }
      rethrow;
    } finally {
      _writing.remove(name);
    }
  }

  @override
  Future<String?> locate(SpeechPack pack) async {
    final file = File('${(await _folder()).path}/${pack.key}');
    return await file.exists() ? file.path : null;
  }

  @override
  Future<void> delete(String key) async {
    final file = File('${(await _folder()).path}/$key');
    if (await file.exists()) await file.delete();
  }
}
