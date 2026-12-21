part of 'vault_session.dart';

extension _VaultOpenPolicy on VaultSession {
  Future<void> _open(String uid, {bool allowConfirmedWipe = true}) async {
    final alias = vaultKeyAlias(uid);
    if (!_markers.persistent) {
      // Markers that do not outlive this launch cannot keep the vault safe.
      return _setStatus(VaultStatus.unavailable);
    }
    final blocked = _blocked[uid];
    if (blocked != null) return _setStatus(blocked);
    // Only a flag that is on may START a vault (create a key or a database);
    // otherwise an existing one is opened as it is.
    final create = _flag == E2eeFlag.on;
    _setStatus(VaultStatus.opening);

    // 0. A wipe still owed for [uid] is finished first, on every path to an
    // open (sign-in, flag on, retry): a half-wiped vault is never used.
    final OwedWipe? owed;
    try {
      owed = await _owedFor(alias);
    } catch (_, stack) {
      _report('markers', stack);
      await _clearStreak(alias, quiet: true);
      return _fail(uid, VaultStatus.unavailable);
    }
    if (owed != null) {
      if (_isOpenFor(alias)) await _closeOpen();
      if (!await _wipeClosed(alias)) {
        await _clearStreak(alias);
        return _fail(uid, VaultStatus.unavailable);
      }
      // The owed wipe is done: nothing of this user is left on the device.
      // Only a flag that is on may start a new vault.
      _vaultKnown = false;
      if (!create) return _setStatus(VaultStatus.off);
    }

    // 1. The owner lock.
    final owner = _owner ??= _createOwner();
    final bool acquired;
    try {
      if (_ownedAlias != null && _ownedAlias != alias) await _releaseOwner();
      _lost = false;
      acquired = await owner.acquireForAlias(alias);
    } catch (_, stack) {
      _report('acquire', stack);
      await _clearStreak(alias);
      return _fail(uid, VaultStatus.unavailable);
    }
    if (!acquired) return _fail(uid, VaultStatus.heldElsewhere);
    _ownedAlias = alias;
    _cancelLost();
    // Right after the grant: the lost stream does not replay.
    _lostSub = owner.lost.listen((_) => _onLost(uid));

    if (_lost || _ownedAlias != alias) {
      return _fail(uid, VaultStatus.heldElsewhere);
    }

    // 2. The cipher.
    final VaultCipher cipher;
    try {
      cipher = await _openCipher(uid, create: create);
    } on VaultKeyException catch (e) {
      if (e.failure == VaultKeyFailure.keyLost) {
        return _onKeyLost(uid, null, allowConfirmedWipe);
      }
      await _clearStreak(alias);
      return _fail(uid, VaultStatus.unavailable);
    } on UnsupportedError {
      await _releaseOwner();
      return _setStatus(VaultStatus.unsupported);
    } catch (_, stack) {
      _report('cipher', stack);
      await _clearStreak(alias);
      return _fail(uid, VaultStatus.unavailable);
    }

    if (_lost || _ownedAlias != alias) {
      await _closeCipher(cipher);
      return _fail(uid, VaultStatus.heldElsewhere);
    }

    // 3. The markers.
    final KnownVault? known;
    try {
      known = await _markers.known(alias);
    } catch (_, stack) {
      _report('markers', stack);
      await _closeCipher(cipher);
      await _clearStreak(alias, quiet: true);
      return _fail(uid, VaultStatus.unavailable);
    }

    if (_lost || _ownedAlias != alias) {
      await _closeCipher(cipher);
      return _fail(uid, VaultStatus.heldElsewhere);
    }

    // 4. The vault; on the web the marker's storage is checked before
    // anything is created. A cipher that does not end up inside a published
    // vault is CLOSED on every path (its key zeroed or its handle dropped;
    // the stored key stays: only a confirmed wipe destroys it).
    final SecureVault vault;
    try {
      vault = await _openVault(
        uid: uid,
        cipher: cipher,
        expectedStorage: known?.storage,
        create: create,
      );
    } on VaultOpenException catch (e) {
      switch (e.status) {
        case VaultStatus.keyLost:
          await _onKeyLost(uid, cipher, allowConfirmedWipe);
          await _closeCipher(cipher);
          return;
        case VaultStatus.storageChanged:
          await _closeCipher(cipher);
          await _clearStreak(alias);
          return _fail(uid, VaultStatus.storageChanged);
        case VaultStatus.unsupported:
          await _closeCipher(cipher);
          await _releaseOwner();
          return _setStatus(VaultStatus.unsupported);
        default:
          await _closeCipher(cipher);
          await _clearStreak(alias);
          // Under create false this is "nothing to open here" (no wipe is
          // owed: step 0 finished or found none): the `on` answer may retry.
          return _fail(uid, VaultStatus.unavailable, soft: !create);
      }
    } catch (_, stack) {
      _report('open', stack);
      await _closeCipher(cipher);
      await _clearStreak(alias);
      return _fail(uid, VaultStatus.unavailable);
    }

    if (_lost || _ownedAlias != alias) {
      // Another tab took the lock while this one was opening.
      await _closeQuietly(vault);
      return _fail(uid, VaultStatus.heldElsewhere);
    }

    // 5. The storage marker: first run of this build, or a new vault. A
    // marked vault found empty and made again is ready (nothing else exists
    // to protect) but reported: its history is gone.
    final recreated = known != null && vault.createdThisOpen;
    if (known == null || vault.createdThisOpen) {
      try {
        await _markers.writeKnown(
          KnownVault(
            alias: alias,
            storage: vault.storageName,
            createdAtMicros: _now().microsecondsSinceEpoch,
          ),
        );
      } catch (_, stack) {
        // A vault without its marker must not be used.
        _report('markers', stack);
        await _closeQuietly(vault);
        await _clearStreak(alias, quiet: true);
        return _fail(uid, VaultStatus.unavailable);
      }
    }
    await _clearStreak(alias);

    // 6. Publish, unless the lock was lost during the steps above (checked
    // synchronously, right before publishing).
    if (_lost || _ownedAlias != alias) {
      await _closeQuietly(vault);
      return _fail(uid, VaultStatus.heldElsewhere);
    }
    _vault = vault;
    _historyLost = recreated;
    _writesOpen = true;
    _vaultKnown = true;
    _openedThisProcess.add(alias);
    _unblock(uid);
    _setStatus(VaultStatus.ready);
    if (recreated) _report('recreated', StackTrace.current);

    // 7. The ready hooks, in registration order, outside the queue: the
    // vault stays ready whatever they do.
    if (_readyHooks.isNotEmpty) unawaited(_runReady(vault));
  }

  Future<void> _runReady(SecureVault vault) async {
    for (final hook in List.of(_readyHooks)) {
      // The vault may be closed, wiped or replaced by now: the rest is
      // skipped once it is no longer the open one.
      if (!identical(this.vault, vault)) return;
      try {
        await hook(vault);
      } catch (_, stack) {
        _report('ready', stack);
      }
    }
  }

  Future<void> _closeQuietly(SecureVault vault) async {
    try {
      await vault.close();
    } catch (_) {}
  }

  /// Ends a cipher that no published vault holds. Never deletes the stored
  /// key (a no-op for a cipher already destroyed or closed).
  Future<void> _closeCipher(VaultCipher? cipher) async {
    if (cipher == null) return;
    try {
      await cipher.close();
    } catch (_) {}
  }

  /// The vault's key does not open it. The first launch that sees this
  /// records it (launch and time) and wipes nothing; only a DIFFERENT launch
  /// at least [kVaultKeyLossConfirmAfter] later that sees it again wipes the
  /// file, then the key, then the markers, and opens a fresh vault. [cipher]
  /// is dropped unused unless the wipe is confirmed while this session still
  /// holds the lock.
  Future<void> _onKeyLost(
    String uid,
    VaultCipher? cipher,
    bool allowConfirmedWipe,
  ) async {
    final alias = vaultKeyAlias(uid);
    final now = _now().microsecondsSinceEpoch;
    final KeyLostSeen? seen;
    try {
      seen = await _markers.keyLostSeen(alias);
    } catch (_, stack) {
      _report('markers', stack);
      await _clearStreak(alias, quiet: true);
      return _fail(uid, VaultStatus.unavailable);
    }
    // No observation yet, or one "from the future" (the clock moved back):
    // this launch records (or restarts) it, so confirmation is never
    // blocked for good.
    if (seen == null || now < seen.atMicros) {
      try {
        await _markers.writeKeyLostSeen(
          alias,
          KeyLostSeen(launchId: _launchId, atMicros: now),
        );
      } catch (_, stack) {
        _report('markers', stack);
        // An unavailable launch: no observation of it may survive (one
        // "from the future" would otherwise stay).
        await _clearStreak(alias, quiet: true);
        return _fail(uid, VaultStatus.unavailable);
      }
      return _fail(uid, VaultStatus.keyLost);
    }
    final confirmed =
        allowConfirmedWipe &&
        seen.launchId != _launchId &&
        now - seen.atMicros >= kVaultKeyLossConfirmAfter.inMicroseconds;
    if (!confirmed) return _fail(uid, VaultStatus.keyLost);
    // Confirmed. With the lock still held the live cipher ends the key;
    // after a lost lock the closed path takes its own lock (or is refused).
    final held = !_lost && _ownedAlias == alias;
    // A cipher the wipe will not destroy is closed before the key goes.
    if (!held) await _closeCipher(cipher);
    final wiped = await _wipeClosed(alias, cipher: held ? cipher : null);
    if (!wiped) {
      // The key stays (a failed file wipe never deletes it); owed.
      return _fail(uid, VaultStatus.keyLost);
    }
    // Everything of this user is gone (markers included).
    _vaultKnown = false;
    if (_flag != E2eeFlag.on) {
      // Only a flag that is on may start a new vault: nothing is re-created.
      await _releaseOwner();
      return _setStatus(VaultStatus.off);
    }
    _setStatus(VaultStatus.opening);
    await _open(uid, allowConfirmedWipe: false);
  }
}
