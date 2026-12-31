import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:uuid/uuid.dart';

import '../core/crypto/crypto_engine.dart';
import '../core/network/api_client.dart';
import '../core/network/app_exception.dart';
import '../core/session/user_ids.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart';
import '../features/graph/data/graph_repository.dart';
import '../features/keys/data/keys_repository.dart';
import '../features/messages/domain/e2ee/search/message_index.dart';
import '../features/messages/domain/messaging_feature_flag.dart';
import '../features/messages/groups/data/groups_repository.dart';
import '../features/messages/groups/data/vault_group_state_store.dart';
import '../features/messages/groups/domain/group_chats.dart';
import '../features/messages/groups/domain/group_crypto.dart';
import '../features/messages/groups/domain/groups_feature_flag.dart';
import '../features/notifications/presentation/bloc/push_cubit.dart';
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'session_wiring.dart';

/// Those of [ids] the user is known not to have blocked: what this session
/// learned of them and, with [ask], one call for the others. Someone the server
/// says nothing about is not known.
Future<Set<String>> knownNotBlocked(
  GraphRepository graph,
  Set<String> ids, {
  required bool ask,
}) async {
  if (ask) await graph.relationshipsFor(ids.toList());
  return {
    for (final id in ids)
      if (graph.cached(id) case final r? when !r.blocking) id,
  };
}

/// How long what waits for [knownBlocked] is held up by a slow network.
const Duration kKnownBlockedWait = Duration(seconds: 2);

/// Those of [ids] the user is known to have blocked: what this session learned
/// of them and, with [ask], one call for the others. Without an answer in
/// [kKnownBlockedWait] it is what was known; the answer counts the next time.
Future<Set<String>> knownBlocked(
  GraphRepository graph,
  Set<String> ids, {
  required bool ask,
}) async {
  if (ask) {
    try {
      await graph.relationshipsFor(ids.toList()).timeout(kKnownBlockedWait);
    } on AppException {
      // No network, or refused.
    } on TimeoutException {
      // It goes on by itself.
    }
  }
  return {
    for (final id in ids)
      if (graph.cached(id)?.blocking ?? false) id,
  };
}

/// Builds the group chats facade for the app's lifetime (bootstrap keeps it
/// out of its own file, which is near the split size).
///
/// - The repository sits behind the `groups` flag gate.
/// - Encryption is built only where the vault is supported ([vaultSupported]);
///   new groups are encrypted while the vault is ready and `e2ee_dm` is on.
/// - On each vault open, a create a killed launch left unanswered is sent
///   again and waiting welcomes are joined (after the device keys' and the
///   direct-message pipeline's hooks, registered before this one).
/// - What waits in the groups' outbox goes out after that, and again when the
///   network ([onlineChanges]) or the app comes back.
/// - A group push or sync nudge pulls that group.
/// - While [deviceRefused] no welcomes are asked for (see
///   [resumeGroupsOnVault]).
GroupChats buildGroupChats({
  required ApiClient apiClient,
  required OnboardingBloc onboardingBloc,
  required VaultSession vaultSession,
  required KeysRepository keysRepository,
  required CryptoEngine Function() engine,
  required GraphRepository graph,
  required PushCubit pushCubit,
  required bool vaultSupported,
  bool Function()? encryptionRequired,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
  void Function()? onExpiringStored,
  Stream<bool>? onlineChanges,
  HiddenMessages? hidden,
  MessageIndex? index,
  bool Function()? deviceRefused,
}) {
  const uuid = Uuid();
  Future<String> newKey() async => uuid.v4();
  final repository = GroupsRepository(
    apiClient: apiClient,
    gate: buildServiceGate(
      onboardingBloc,
      kFeatureGroups,
      onUnexpectedError: onUnexpectedError,
    ),
  );
  final crypto = vaultSupported
      ? GroupCrypto(
          store: VaultGroupStateStore(vaultSession),
          engine: engine,
          api: repository,
          keys: KeysGroupClaims(keysRepository),
          ownUserId: () => onboardingBloc.state.myUserId ?? '',
          newKey: newKey,
          // Device upkeep (audit PR 1.4): the caller's active key devices,
          // without one the new-device hold still holds (audit P1-14: the
          // server refuses it as a welcome target until it is approved).
          ownDeviceIds: () async => [
            for (final d in (await keysRepository.listMine()).devices)
              if (!d.inactive &&
                  !(d.hasHeldUntil() &&
                      d.heldUntil.toDateTime().isAfter(DateTime.now())))
                d.deviceId,
          ],
          // Disappearing group messages (audit PR 3.4): the vault's sweeper.
          onExpiringStored: onExpiringStored,
        )
      : null;
  bool groupsOn() =>
      onboardingBloc.state.enabledFeatures.contains(kFeatureGroups);
  final chats = GroupChats(
    repository: repository,
    crypto: crypto,
    canEncrypt: () =>
        vaultSession.status.value == VaultStatus.ready &&
        onboardingBloc.state.enabledFeatures.contains(kFeatureE2eeDm),
    encryptionRequired: encryptionRequired ?? e2eeRequiredOf(onboardingBloc),
    newKey: newKey,
    hidden: hidden,
    index: index,
    notBlocked: (ids, {required ask}) => knownNotBlocked(graph, ids, ask: ask),
    blockedAmong: (ids, {required ask}) => knownBlocked(graph, ids, ask: ask),
    outboxOn: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureGroupsOutbox),
    onUnexpectedError: onUnexpectedError,
  );
  var lastUserId = onboardingBloc.state.myUserId;
  final pushes = GroupPushRefresh(
    refresh: chats.onPush,
    available: () =>
        lastUserId != null &&
        lastUserId!.isNotEmpty &&
        lastUserId == onboardingBloc.state.myUserId &&
        groupsOn() &&
        vaultSession.status.value == VaultStatus.ready,
    report: onUnexpectedError,
  );
  onboardingBloc.stream.listen((state) {
    if (state.myUserId != lastUserId) {
      lastUserId = state.myUserId;
      pushes.clearSession();
      chats.clearSession();
    }
    pushes.resume();
  });
  if (crypto != null) {
    vaultSession.addVaultReadyHook((_) async {
      if (!groupsOn()) return;
      pushes.resume();
      final session = pushes.session;
      // Never holds the ready hooks up: each step runs isolated so a failure
      // in pending-create recovery never blocks joining pending welcomes.
      unawaited(
        Future(
          () => resumeGroupsOnVault(
            live: () => session == pushes.session,
            deviceRefused: deviceRefused ?? () => false,
            resumePendingCreate: crypto.resumePendingCreate,
            joinFromWelcomes: crypto.joinFromWelcomes,
            drainAll: chats.drainAll,
            report: onUnexpectedError,
          ),
        ),
      );
    });
    void drain() {
      if (groupsOn()) unawaited(chats.drainAll());
    }

    // Both live as long as the app.
    onlineChanges?.listen((online) {
      if (online) drain();
    });
    AppLifecycleListener(onResume: drain);
    var previous = pushCubit.state.groupPushes;
    pushCubit.stream.listen((state) {
      final grew = state.groupPushes > previous;
      previous = state.groupPushes;
      if (grew && groupsOn() && state.lastGroupId.isNotEmpty) {
        pushes.receive(state.lastGroupId);
      }
    });
  }
  return chats;
}

/// What the groups do once a vault is open: a create that a killed launch left
/// unanswered, the welcomes that wait, then what an earlier launch wrote and
/// did not send. Each step runs whatever the one before did, and none once
/// [live] says the session is another.
///
/// [deviceRefused]: the key directory has not let this device in (the person
/// is at the device limit, or removed it from another device). It can have no
/// welcomes, and the server answers a device it does not know with a
/// validation error, which would be reported as a bug at every start.
Future<void> resumeGroupsOnVault({
  required bool Function() live,
  required bool Function() deviceRefused,
  required Future<void> Function() resumePendingCreate,
  required Future<void> Function() joinFromWelcomes,
  required Future<void> Function() drainAll,
  void Function(Object error, StackTrace stack)? report,
}) async {
  Future<void> step(Future<void> Function() run) async {
    try {
      await run();
    } on NetworkException {
      // Offline: the next vault open or push tries again.
    } on Object catch (e, s) {
      report?.call(e, s);
    }
  }

  if (!live()) return;
  await step(resumePendingCreate);
  if (!live()) return;
  if (!deviceRefused()) await step(joinFromWelcomes);
  if (!live()) return;
  await drainAll();
}

/// Coalesces missed nudges until the same account has a live vault again.
class GroupPushRefresh {
  GroupPushRefresh({
    required this.refresh,
    required this.available,
    this.report,
  });
  final Future<void> Function(String) refresh;
  final bool Function() available;
  final void Function(Object, StackTrace)? report;
  // True for a fresh push, false for its one allowed reconciliation.
  final _pending = <String, bool>{};
  int _session = 0;
  int get session => _session;
  void clearSession() {
    _session++;
    _pending.clear();
  }

  void receive(String id) {
    _pending[id] = true;
    resume();
  }

  void resume() {
    if (_pending.isEmpty || !available()) return;
    final batch = _pending.entries.toList();
    _pending.clear();
    for (final entry in batch) {
      unawaited(_run(entry.key, _session, canRetry: entry.value));
    }
  }

  Future<void> _run(String id, int session, {required bool canRetry}) async {
    try {
      await refresh(id);
    } catch (_) {
      if (session != _session) return;
      if (canRetry) _pending[id] ??= false;
      report?.call(StateError('groupPushRefresh'), StackTrace.current);
    }
  }
}
