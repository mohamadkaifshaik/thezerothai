import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../core/crypto/crypto_engine.dart';
import '../core/network/api_client.dart';
import '../core/session/user_ids.dart';
import '../core/vault/vault_session.dart';
import '../features/keys/data/keys_repository.dart';
import '../features/messages/data/chat_images_repository.dart';
import '../features/messages/data/message_archives_repository.dart';
import '../features/messages/domain/history/message_history.dart';
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'session_wiring.dart';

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
