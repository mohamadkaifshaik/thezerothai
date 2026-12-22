import 'dart:io';

/// Deletes the copy the file picker made at [path]. Only in the app's own cache
/// (the folder above Dart's `systemTemp`, which Android puts beside it): never
/// a file of the person's.
Future<void> deletePickedCopy(String path, {Directory? temp}) async {
  try {
    final file = await File(path).resolveSymbolicLinks();
    final own = (temp ?? Directory.systemTemp).parent;
    final root = await own.resolveSymbolicLinks();
    final inside = file.startsWith('$root/')
        ? file.substring(root.length + 1).split('/')
        : const <String>[];
    // <cache>/<a folder of its own>/<name>
    if (inside.length != 3 ||
        !const {'cache', 'code_cache'}.contains(inside[0])) {
      return;
    }
    await File(file).parent.delete(recursive: true);
  } on FileSystemException {
    // Already gone.
  }
}
