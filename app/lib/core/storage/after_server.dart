/// Runs [write], which stores on this device what the server has already done.
///
/// A failure (the disk is full) is dropped: the call succeeded, and telling the
/// user it did not would have them do it again. The next read from the server
/// brings this device up to date.
Future<void> storeAfterServer(Future<void> Function() write) async {
  try {
    await write();
  } on Object {
    // Best effort: see above.
  }
}
