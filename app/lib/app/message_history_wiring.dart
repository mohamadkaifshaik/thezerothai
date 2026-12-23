import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../core/crypto/crypto_engine.dart';
import '../core/network/api_client.dart';
import '../core/session/user_ids.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart';
import '../features/keys/data/keys_repository.dart';
import '../features/messages/data/chat_images_repository.dart';
import '../features/messages/data/message_archives_repository.dart';
import '../features/messages/domain/history/message_backup.dart';
import '../features/messages/domain/history/message_history.dart';
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'session_wiring.dart';

/// Builds the backup of this device's messages (flag
/// `encrypted_backup`), where the vault is supported. One that is due is made
/// [after] the vault opened, when the app has its first work done.
MessageBackup buildMessageBackup({
  required ApiClient apiClient,
  required OnboardingBloc onboardingBloc,
  required VaultSession vaultSession,
  required CryptoEngine Function() engine,
  required bool Function() metered,
  void Function()? onStored,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
  Duration after = const Duration(minutes: 1),
}) {
  final gate = buildServiceGate(
    onboardingBloc,
    kFeatureEncryptedBackup,
    onUnexpectedError: onUnexpectedError,
  );
  final backup = MessageBackup(
    session: vaultSession,
    engine: engine,
    api: MessageBackupsRepository(
      apiClient: apiClient,
      gate: gate,
      files: ChatImagesRepository(
        apiClient: apiClient,
        gate: gate,
        httpClient: http.Client(),
      ),
    ),
    onStored: onStored,
  );
  keepMessageBackup(
    backup,
    vaultSession: vaultSession,
    on: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureEncryptedBackup),
    metered: metered,
    after: after,
  );
  return backup;
}

/// Makes the backup that is due, [after] each opening of the vault, while [on].
void keepMessageBackup(
  MessageBackup backup, {
  required VaultSession vaultSession,
  required bool Function() on,
  required bool Function() metered,
  required Duration after,
}) {
  Timer? timer;
  vaultSession.addVaultReadyHook((_) async {
    timer?.cancel();
    timer = Timer(after, () {
      if (!on()) return;
      // Offline, or the vault closed: the next opening makes it.
      unawaited(
        backup
            .backUpIfDue(metered: metered())
            .then((_) {}, onError: (Object _) {}),
      );
    });
  });
  vaultSession.status.addListener(() {
    if (vaultSession.status.value != VaultStatus.ready) timer?.cancel();
  });
}

/// Builds the message history between the devices of a person (flag
/// `history_transfer`), where the vault is supported.
MessageHistory buildMessageHistory({
  required ApiClient apiClient,
  required OnboardingBloc onboardingBloc,
  required VaultSession vaultSession,
  required KeysRepository keysRepository,
  required CryptoEngine Function() engine,
  void Function()? onStored,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  final gate = buildServiceGate(
    onboardingBloc,
    kFeatureHistoryTransfer,
    onUnexpectedError: onUnexpectedError,
  );
  return MessageHistory(
    session: vaultSession,
    engine: engine,
    api: MessageArchivesRepository(
      apiClient: apiClient,
      gate: gate,
      files: ChatImagesRepository(
        apiClient: apiClient,
        gate: gate,
        httpClient: http.Client(),
      ),
    ),
    keys: DirectoryOwnKeys(
      keysRepository,
      ownUserId: () => onboardingBloc.state.myUserId ?? '',
      newKey: const Uuid().v4,
    ),
    onStored: onStored,
  );
}
