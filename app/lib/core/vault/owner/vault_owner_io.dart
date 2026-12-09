// The native vault owner: coordinates cross-isolate / cross-process ownership
// of the encrypted vault file on Android and iOS using an OS-level advisory
// file lock (RandomAccessFile.lock) when a lockDirectory is provided.
// When lockDirectory is null (pure in-memory unit tests), ownership is granted
// immediately. Reached through the conditional import in vault_owner.dart.
import 'dart:async';
import 'dart:io';

import 'package:dzeroth/core/vault/cipher/vault_cipher.dart' show requireVaultKeyAlias;
import 'package:dzeroth/core/vault/owner/vault_owner.dart';

VaultOwner createPlatformVaultOwner({Directory? lockDirectory}) =>
    IoVaultOwner(lockDirectory: lockDirectory);

/// Coordinates exclusive access to a vault file across Flutter isolates
/// (e.g., foreground UI isolate vs FCM background isolate) and native extensions
/// (e.g., iOS Notification Service Extension) via an OS advisory file lock.
class VaultFileLock {
  VaultFileLock(this.lockFile);

  // POSIX fcntl locks are per-process, not per-file-descriptor: a second
  // RandomAccessFile.lock() in the same OS process succeeds instead of
  // blocking, and closing it drops the first descriptor's lock. Track held
  // canonical paths in-process so concurrent owners in the same process
  // serialize cleanly on Linux/macOS/Android/iOS as well as Windows.
  static final Set<String> _inProcessHeld = <String>{};

  final File lockFile;
  RandomAccessFile? _handle;
  String? _heldKey;

  bool get isHeld => _handle != null;

  /// Attempts to acquire an exclusive non-blocking OS lock on [lockFile],
  /// retrying every [retryInterval] up to [timeout]. Returns true if acquired,
  /// false if another isolate/process holds the lock past [timeout].
  Future<bool> tryAcquire({
    Duration timeout = const Duration(seconds: 4),
    Duration retryInterval = const Duration(milliseconds: 50),
  }) async {
    if (_handle != null) return true;
    final deadline = DateTime.now().add(timeout);
    await lockFile.parent.create(recursive: true);
    final key = lockFile.absolute.path;
    while (true) {
      if (_inProcessHeld.contains(key)) {
        if (!DateTime.now().isBefore(deadline)) {
          return false;
        }
        await Future<void>.delayed(retryInterval);
        continue;
      }
      _inProcessHeld.add(key);
      RandomAccessFile? raf;
      try {
        raf = await lockFile.open(mode: FileMode.writeOnlyAppend);
        await raf.lock(FileLock.exclusive);
        _handle = raf;
        _heldKey = key;
        return true;
      } on FileSystemException {
        _inProcessHeld.remove(key);
        await raf?.close();
        if (!DateTime.now().isBefore(deadline)) {
          return false;
        }
        await Future<void>.delayed(retryInterval);
      }
    }
  }

  /// Releases the OS advisory lock and closes the file descriptor.
  Future<void> release() async {
    final raf = _handle;
    final key = _heldKey;
    _handle = null;
    _heldKey = null;
    if (raf != null) {
      try {
        await raf.unlock();
      } catch (_) {
        // Best-effort unlock; closing the handle also releases the OS lock.
      }
      try {
        await raf.close();
      } catch (_) {}
    }
    if (key != null) {
      _inProcessHeld.remove(key);
    }
  }
}

/// Native [VaultOwner] backed by [VaultFileLock] when [lockDirectory] is set,
/// or always-owning when [lockDirectory] is null (in-memory tests).
class IoVaultOwner implements VaultOwner {
  IoVaultOwner({
    Directory? lockDirectory,
    Duration acquireTimeout = const Duration(seconds: 4),
  }) : _lockDirectory = lockDirectory,
       _acquireTimeout = acquireTimeout;

  final Directory? _lockDirectory;
  final Duration _acquireTimeout;
  VaultFileLock? _lock;

  @override
  bool get supported => true;

  @override
  Future<bool> acquire(String uid) async => true;

  @override
  Future<bool> acquireForAlias(String alias) async {
    requireVaultKeyAlias(alias);
    final dir = _lockDirectory;
    if (dir == null) return true;
    await release();
    final safeName = alias.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final lock = VaultFileLock(File('${dir.path}/$safeName.lock'));
    final acquired = await lock.tryAcquire(timeout: _acquireTimeout);
    if (!acquired) return false;
    _lock = lock;
    return true;
  }

  @override
  Future<void> release() async {
    final lock = _lock;
    _lock = null;
    if (lock != null) {
      await lock.release();
    }
  }

  @override
  Stream<void> get lost => const Stream<void>.empty();
}
