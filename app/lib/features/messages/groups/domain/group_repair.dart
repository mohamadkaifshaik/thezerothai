part of 'group_crypto.dart';

// What keeps an encrypted group working when something fails (audit R1, R2):
// catching up on commits and generations, failures that may pass, the commit
// no device can apply, and the admin's reset.

/// The least time between two attempts on a message or commit the engine
/// failed on for a reason that may pass.
const Duration kGroupRetrySpacing = Duration(minutes: 1);

/// The devices one commit can welcome (the server's `MaxGroupWelcomeDevices`).
const int kGroupWelcomeDevicesMax = 50;

/// The same with `groups_large` on: a server that knows the flag takes them.
const int kGroupWelcomeDevicesLarge = 100;

enum _Opened { stored, skipped, later, engineDown, lost }

enum _Failure { later, engineDown, final_ }

/// What one [GroupCrypto._openEpoch] did.
class _Opening {
  const _Opening(this.stored, {this.retryAfter, this.lost = false});

  final int stored;
  final Duration? retryAfter;
  final bool lost;
}

enum _CatchUpEnd {
  /// Every listed commit of the generation is applied.
  done,

  /// A commit of a newer generation is listed: the group was reset.
  newGeneration,

  /// A commit removed this device.
  removed,

  /// The state can never move on (a gap, or it is unusable).
  lost,

  /// The commit cannot be applied.
  badCommit,

  /// The engine failed in a way that may pass.
  later,
}

class _CatchUp {
  const _CatchUp(
    this.kind,
    this.generation,
    this.stored, {
    this.complete = true,
    this.bad,
    this.retryAfter,
  });

  final _CatchUpEnd kind;

  /// The generation it caught up on.
  final int generation;
  final int stored;

  /// False when more commits are listed than one pass follows.
  final bool complete;
  final pb.GroupCommit? bad;
  final Duration? retryAfter;
}

int _generationOf(pb.Group group) {
  final g = group.mlsGeneration.toInt();
  return g < kGroupFirstGeneration ? kGroupFirstGeneration : g;
}

/// The pair [m] was built in (a row without a generation is from the first).
MlsPair _pairOf(pb.GroupMessage m) {
  final g = m.mlsGeneration.toInt();
  return MlsPair(
    g < kGroupFirstGeneration ? kGroupFirstGeneration : g,
    m.mlsEpoch.toInt(),
  );
}

bool _isCurrent(pb.Group group, GroupLocal local) =>
    _generationOf(group) == local.generation &&
    group.mlsEpoch.toInt() == local.epoch;

extension _GroupCatchUp on GroupCrypto {
  /// Applies the listed commits of the state's generation in order, opening
  /// each epoch's messages before its commit moves the state on.
  Future<_CatchUp> _catchUp(
    String groupId,
    pb.Group group,
    List<pb.GroupMessage> waiting,
    String me,
  ) async {
    final start = await _local(groupId);
    final generation = start.generation;
    var stored = 0;
    var after = start.afterEpoch;
    _CatchUp end(
      _CatchUpEnd kind, {
      bool complete = true,
      pb.GroupCommit? bad,
      Duration? retryAfter,
    }) => _CatchUp(
      kind,
      generation,
      stored,
      complete: complete,
      bad: bad,
      retryAfter: retryAfter,
    );
    for (var page = 0; page < kGroupCommitPagesMax; page++) {
      final resp = await _api.listCommits(
        pb.ListGroupCommitsRequest(
          groupId: groupId,
          afterGeneration: Int64(generation),
          afterEpoch: Int64(after),
        ),
      );
      for (final c in resp.commits) {
        if (c.mlsGeneration.toInt() > generation) {
          return end(_CatchUpEnd.newGeneration);
        }
        final current = await _local(groupId);
        final epoch = c.mlsEpoch.toInt();
        if (epoch < current.epoch) {
          after = epoch;
          continue;
        }
        final opened = await _openEpoch(groupId, group, waiting);
        stored += opened.stored;
        if (opened.lost || epoch != current.epoch) {
          return end(_CatchUpEnd.lost);
        }
        // A message still to be tried again must stay within the epochs the
        // engine can open: the commit that would end that waits for it.
        final kept = waiting.any((m) {
          final p = _pairOf(m);
          return p.generation == generation &&
              p.epoch <= epoch &&
              epoch + 1 - p.epoch > kGroupPastEpochs;
        });
        if (kept) {
          return end(_CatchUpEnd.later, retryAfter: kGroupRetrySpacing);
        }
        switch (await _applyCommit(groupId, c, me)) {
          case _Applied.applied:
            after = epoch;
          case _Applied.removed:
            return end(_CatchUpEnd.removed);
          case _Applied.lost:
            return end(_CatchUpEnd.lost);
          case _Applied.later:
            return end(_CatchUpEnd.later, retryAfter: kGroupRetrySpacing);
          case _Applied.bad:
            return end(_CatchUpEnd.badCommit, bad: c);
        }
      }
      if (!resp.hasMore) return end(_CatchUpEnd.done);
    }
    return end(_CatchUpEnd.done, complete: false);
  }

  /// Applies one listed commit (or confirms this device's own pending one).
  Future<_Applied> _applyCommit(
    String groupId,
    pb.GroupCommit c,
    String me,
  ) async {
    final id = 'commit:${c.mlsGeneration}:${c.mlsEpoch}';
    if (await _tooSoon(groupId, id)) return _Applied.later;
    var ours = false;
    try {
      return await _store.write(() async {
        final device = await _device();
        final local = await _local(groupId);
        final engine = _engine();
        final pending = local.pending;
        final Uint8List next;
        if (pending != null &&
            pending.builtOn == c.mlsEpoch.toInt() &&
            c.senderId == me &&
            GroupCrypto._sameBytes(pending.commit, c.commit)) {
          ours = true;
          next = await engine.confirmCommit(device.state, local.state);
        } else {
          // Its own commit with nothing pending any more can't be applied, and
          // no one else is to blame.
          ours =
              c.senderId == me &&
              c.senderDeviceId == utf8.decode(device.id, allowMalformed: true);
          final res = await engine.process(
            device.state,
            pending == null
                ? local.state
                : await engine.discardCommit(device.state, local.state),
            Uint8List.fromList(c.commit),
          );
          final event = res.event;
          if (event is! MlsCommitEvent || event.epoch != local.epoch + 1) {
            throw const MlsException(MlsErrorCode.badInput, 'not a commit');
          }
          if (event.selfRemoved) {
            await _store.deleteGroup(groupId);
            return _Applied.removed;
          }
          next = res.groupState;
        }
        await _store.putGroup(
          local.copyWith(
            state: next,
            epoch: local.epoch + 1,
            afterEpoch: c.mlsEpoch.toInt(),
            clearPending: true,
          ),
        );
        await _clearRetry(groupId, id);
        return _Applied.applied;
      });
    } on MlsException catch (e) {
      switch (e.code) {
        case MlsErrorCode.evicted:
          await _store.write(() => _store.deleteGroup(groupId));
          return _Applied.removed;
        case MlsErrorCode.internal ||
            MlsErrorCode.deadline ||
            MlsErrorCode.unavailable:
          final failure = await _failed(groupId, id, e.code);
          if (failure != _Failure.final_) return _Applied.later;
          return ours ? _Applied.lost : _Applied.bad;
        case MlsErrorCode.corruptState ||
            MlsErrorCode.pendingCommit ||
            MlsErrorCode.noPendingCommit:
          return _Applied.lost;
        default:
          return ours ? _Applied.lost : _Applied.bad;
      }
    }
  }

  /// Whether the last failure on [id] is too recent to try it again.
  Future<bool> _tooSoon(String groupId, String id) async {
    final last = (await _store.retries(groupId))[id];
    if (last == null) return false;
    final age = GroupCrypto._micros(_now()) - last.atMicros;
    return age >= 0 && age < kGroupRetrySpacing.inMicroseconds;
  }

  /// Counts a failure on [id] that may pass. It counts only while the engine
  /// still answers for this group: an engine that is down is not the
  /// message's fault, and nothing is given up for it.
  Future<_Failure> _failed(String groupId, String id, MlsErrorCode code) async {
    if (code == MlsErrorCode.unavailable) return _Failure.engineDown;
    try {
      await _engine().describe((await _local(groupId)).state);
    } on MlsException catch (e) {
      return e.code == MlsErrorCode.corruptState
          ? _Failure.final_
          : _Failure.engineDown;
    }
    final all = {...await _store.retries(groupId)};
    final count = (all.remove(id)?.count ?? 0) + 1;
    final last = count >= kDeferredStrikes;
    if (!last) {
      all[id] = GroupRetry(count: count, atMicros: GroupCrypto._micros(_now()));
    }
    await _store.write(() => _store.putRetries(groupId, all));
    return last ? _Failure.final_ : _Failure.later;
  }

  /// Forgets the failures on [id]. Runs inside a [GroupStateStore.write].
  Future<void> _clearRetry(String groupId, String id) async {
    final all = await _store.retries(groupId);
    if (!all.containsKey(id)) return;
    await _store.putRetries(groupId, {...all}..remove(id));
  }

  /// Remembers the commit this device is stopped at, with who sent it.
  Future<GroupRepair> _markRepair(
    String groupId,
    pb.Group group,
    pb.GroupCommit c,
  ) async {
    String? code;
    if (c.senderDeviceId.isNotEmpty) {
      try {
        final tree = await _engine().describe((await _local(groupId)).state);
        for (final m in tree.members) {
          if (utf8.decode(m.deviceId, allowMalformed: true) ==
              c.senderDeviceId) {
            code = deviceCode(m.signaturePublicKey);
          }
        }
      } on MlsException {
        // Named without its code.
      }
    }
    final mark = GroupRepair(
      generation: c.mlsGeneration.toInt(),
      epoch: c.mlsEpoch.toInt(),
      senderId: c.senderId,
      senderDeviceId: c.senderDeviceId,
      senderDeviceCode: code,
    );
    final old = await _store.repair(groupId);
    if (mark.sameCommit(old)) return old!;
    await _store.write(() => _store.putRepair(groupId, mark));
    return mark;
  }

  /// Keeps every waiting message of a generation before [group]'s as one this
  /// device cannot read: its keys are gone with the generation.
  Future<int> _closeGenerations(
    String groupId,
    pb.Group group,
    List<pb.GroupMessage> waiting,
  ) async {
    var stored = 0;
    for (final m in [...waiting]) {
      if (_pairOf(m).generation >= _generationOf(group)) continue;
      waiting.remove(m);
      if (await _unreadable(groupId, m) == _Opened.stored) stored++;
    }
    return stored;
  }

  /// Moves this device to [group]'s generation: with the reset it sent itself
  /// (its answer was lost), else with a welcome. False when there is neither;
  /// the state of an older generation is then gone and the device must ask to
  /// be added.
  Future<bool> _adoptGeneration(String groupId, pb.Group group) async {
    final target = _generationOf(group);
    final mine = await _store.pendingReset(groupId);
    if (mine != null && mine.generation <= target) {
      if (mine.generation == target && await _isStored(groupId, mine)) {
        await _install(groupId, mine);
        return true;
      }
      await _store.write(() => _store.putPendingReset(groupId, null));
    }
    await _welcomes.join(_device, replace: groupId);
    final local = await _store.group(groupId);
    if (local == null) return false;
    if (local.generation >= target) return true;
    await _store.write(() => _store.deleteGroup(groupId));
    return false;
  }

  /// Whether the server's reset to [mine]'s generation is the one this device
  /// sent.
  Future<bool> _isStored(String groupId, GroupPendingReset mine) async {
    final resp = await _api.listCommits(
      pb.ListGroupCommitsRequest(
        groupId: groupId,
        afterGeneration: mine.request.expectedGeneration,
        afterEpoch: Int64(kMaxPairComponent),
      ),
    );
    if (resp.commits.isEmpty) return false;
    final c = resp.commits.first;
    return c.mlsGeneration.toInt() == mine.generation &&
        c.mlsEpoch.toInt() == 0 &&
        GroupCrypto._sameBytes(c.commit, mine.request.change.commit);
  }

  /// Takes the state of an accepted reset this device sent.
  Future<void> _install(String groupId, GroupPendingReset reset) =>
      _store.write(() async {
        final device = await _device();
        final old = await _store.group(groupId);
        await _store.putGroup(
          GroupLocal(
            groupId: groupId,
            generation: reset.generation,
            epoch: 1,
            state: await _engine().confirmCommit(device.state, reset.state),
            afterEpoch: 0,
            sinceToken: old?.sinceToken ?? '',
          ),
        );
        await _store.putPendingReset(groupId, null);
        await _store.putRepair(groupId, null);
        await _store.putRetries(groupId, const {});
        await _store.putLastSelfUpdate(groupId, GroupCrypto._micros(_now()));
      });
}

enum _Applied { applied, removed, lost, later, bad }

/// An admin's reset of a group's encryption.
extension GroupReset on GroupCrypto {
  /// Starts [groupId]'s next generation: a new MLS group made by this device
  /// that welcomes the members' devices (one of each member first, up to
  /// one commit takes; the server lists the rest for rejoining).
  /// The history on every device stays; messages of the old generation that a
  /// device had not opened stay unreadable on it.
  ///
  /// [generation] is the one the admin saw stopped. When the group has moved
  /// on from it (another admin was first), this device follows that reset and
  /// answers the group: there is only ever one per generation.
  Future<pb.Group> resetEncryption(
    String groupId, {
    required int generation,
  }) => _locks.run(groupId, () async {
    // What the old generation still gives, and a reset already made.
    final report = await _syncLocked(groupId);
    final before = report.group ?? await _api.getGroup(groupId);
    if (_generationOf(before) > generation) return before;
    var pending = await _store.pendingReset(groupId);
    if (pending == null) {
      pending = await _buildReset(groupId, before);
      final built = pending;
      await _store.write(() => _store.putPendingReset(groupId, built));
    }
    final request = pending.request;
    try {
      final group = await _unknownOutcomeRetry(
        () => _api.resetEncryption(request),
      );
      // A replay of a reset that was itself reset since has nothing to take.
      if (_generationOf(group) == pending.generation) {
        await _install(groupId, pending);
      }
      await _syncLocked(groupId);
      return group;
    } on NetworkException {
      rethrow; // kept: the next sync recognises it, the next try repeats it
    } on StaleEpochException {
      await _store.write(() => _store.putPendingReset(groupId, null));
      final now = await _syncLocked(groupId);
      return now.group ?? await _api.getGroup(groupId);
    } on AppException {
      await _store.write(() => _store.putPendingReset(groupId, null));
      rethrow;
    }
  });

  Future<GroupPendingReset> _buildReset(String groupId, pb.Group group) async {
    final me = _ownUserId();
    final device = await _device();
    final ownId = utf8.decode(device.id);
    final members = [
      for (final m in group.members)
        if (m.user.userId.isNotEmpty) m.user.userId,
    ];
    final lists = await _lookUp([...members, me], groupId: groupId);
    final others = <List<_Claimed>>[];
    final own = <List<_Claimed>>[];
    await GroupCrypto._someAtOnce(members, (uid) async {
      final claimed = await _claim(
        uid,
        excludeDeviceId: uid == me ? ownId : '',
        optional: true,
        groupId: uid == me ? '' : groupId,
        lists: lists,
      );
      if (claimed.isNotEmpty) (uid == me ? own : others).add(claimed);
    });
    if (others.isEmpty) {
      throw const GroupCryptoException(GroupCryptoFailure.nobodyToAdd);
    }
    final (packages, _) = _firstWelcomes([...others, ...own]);
    final engine = _engine();
    final empty = await engine.createGroup(
      device.state,
      await engine.randomBytes(32),
    );
    final built = await engine.commitChange(
      device.state,
      empty,
      addKeyPackages: [for (final p in packages) p.keyPackage],
    );
    return GroupPendingReset(
      request: pb.ResetGroupEncryptionRequest(
        idempotencyKey: await _newKey(),
        groupId: groupId,
        expectedGeneration: Int64(_generationOf(group)),
        change: pb.GroupMlsChange(
          commit: built.commit,
          welcome: built.welcome,
          welcomeDeviceIds: [for (final p in packages) p.deviceId],
          senderDeviceId: ownId,
        ),
      ),
      state: built.groupState,
    );
  }
}
