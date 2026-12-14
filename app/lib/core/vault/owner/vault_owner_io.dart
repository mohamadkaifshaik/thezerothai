// The native vault owner: coordinates cross-isolate / cross-process ownership
// of the encrypted vault file on Android and iOS using an OS-level advisory
// file lock (RandomAccessFile.lock) when a lockDirectory is provided.
// When lockDirectory is null (pure in-memory unit tests), ownership is granted
// immediately. Reached through the conditional import in vault_owner.dart.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:dzeroth/core/vault/cipher/vault_cipher.dart'
    show requireVaultKeyAlias, vaultKeyAlias;
import 'package:dzeroth/core/vault/owner/vault_owner.dart';

VaultOwner createPlatformVaultOwner({Directory? lockDirectory}) =>
    IoVaultOwner(lockDirectory: lockDirectory);

/// Coordinates exclusive access to a vault file across Flutter isolates
/// (e.g., foreground UI isolate vs FCM background isolate) and native extensions
/// (e.g., iOS Notification Service Extension) via [IsolateNameServer] (within
/// the same OS process) and an OS advisory file lock (across processes).
class VaultFileLock {
  VaultFileLock(this.lockFile);

  // POSIX fcntl locks are per-process, not per-file-descriptor: a second
  // RandomAccessFile.lock() in the same OS process succeeds instead of
  // blocking, and closing it drops the first descriptor's lock. Track held
  // paths in-isolate AND across isolates via IsolateNameServer so concurrent
  // owners in the same process serialize cleanly on Linux/macOS/Android/iOS
  // as well as Windows.
  static final Set<String> _inProcessHeld = <String>{};

  final File lockFile;
  RandomAccessFile? _handle;
  String? _heldKey;
  ReceivePort? _isolatePort;
  String? _isolatePortName;

  bool get isHeld => _handle != null;

  /// Attempts to acquire an exclusive non-blocking cross-isolate + OS lock on
  /// [lockFile], retrying every [retryInterval] up to [timeout]. Returns true
  /// if acquired, false if another isolate/process holds the lock past
  /// [timeout].
  Future<bool> tryAcquire({
    Duration timeout = const Duration(seconds: 4),
    Duration retryInterval = const Duration(milliseconds: 50),
  }) async {
    if (_handle != null) return true;
    final stopwatch = Stopwatch()..start();
    await lockFile.parent.create(recursive: true);
    final key = lockFile.absolute.path;
    final portName = 'dzeroth_vault_lock:$key';
    while (true) {
      if (_inProcessHeld.contains(key)) {
        if (stopwatch.elapsed >= timeout) {
          return false;
        }
        await Future<void>.delayed(retryInterval);
        continue;
      }
      final port = ReceivePort();
      final registered = IsolateNameServer.registerPortWithName(
        port.sendPort,
        portName,
      );
      if (!registered) {
        port.close();
        if (stopwatch.elapsed >= timeout) {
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
        _isolatePort = port;
        _isolatePortName = portName;
        return true;
      } on FileSystemException {
        _inProcessHeld.remove(key);
        IsolateNameServer.removePortNameMapping(portName);
        port.close();
        await raf?.close();
        if (stopwatch.elapsed >= timeout) {
          return false;
        }
        await Future<void>.delayed(retryInterval);
      } on Object {
        _inProcessHeld.remove(key);
        IsolateNameServer.removePortNameMapping(portName);
        port.close();
        await raf?.close();
        rethrow;
      }
    }
  }

  /// Releases the OS advisory lock, cross-isolate registration, and file handle.
  Future<void> release() async {
    final raf = _handle;
    final key = _heldKey;
    final port = _isolatePort;
    final portName = _isolatePortName;
    _handle = null;
    _heldKey = null;
    _isolatePort = null;
    _isolatePortName = null;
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
    if (portName != null) {
      IsolateNameServer.removePortNameMapping(portName);
    }
    port?.close();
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
  String? _heldAlias;

  @override
  bool get supported => true;

  @override
  Future<bool> acquire(String uid) => acquireForAlias(vaultKeyAlias(uid));

  @override
  Future<bool> acquireForAlias(String alias) {
    requireVaultKeyAlias(alias);
    if (_heldAlias == alias) return Future<bool>.value(true);
    if (_heldAlias != null) {
      throw StateError(
        'VaultOwner already holds $_heldAlias; call release() before acquiring $alias.',
      );
    }
    final dir = _lockDirectory;
    if (dir == null) {
      _heldAlias = alias;
      return Future<bool>.value(true);
    }
    return _acquireLocked(alias, dir);
  }

  Future<bool> _acquireLocked(String alias, Directory dir) async {
    final safeName = alias.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final lock = VaultFileLock(File('${dir.path}/$safeName.lock'));
    final acquired = await lock.tryAcquire(timeout: _acquireTimeout);
    if (!acquired) return false;
    _lock = lock;
    _heldAlias = alias;
    return true;
  }

  @override
  Future<void> release() async {
    _heldAlias = null;
    final lock = _lock;
    _lock = null;
    if (lock != null) {
      await lock.release();
    }
  }

  @override
  Stream<void> get lost => const Stream<void>.empty();
}
