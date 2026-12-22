import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../core/crypto/crypto_engine.dart';
import '../core/network/api_client.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart';
import '../features/messages/data/chat_images_repository.dart';
import '../features/messages/data/vault_chat_media_store.dart';
import '../features/messages/domain/chat_files.dart';
import '../features/messages/domain/chat_images.dart';
import '../features/messages/domain/chat_media_sends.dart';
import '../features/messages/domain/chat_videos.dart';
import '../features/messages/data/files/device_chat_file_picker.dart';
import '../features/messages/data/files/device_chat_file_saver.dart';
import '../features/messages/data/video/chat_video_stage.dart';
import '../features/messages/data/voice/device_voice_player.dart';
import '../features/messages/data/voice/device_voice_recorder.dart';
import '../features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import '../features/messages/domain/voice_messages.dart';
import '../features/messages/groups/domain/group_chats.dart';
import '../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'session_wiring.dart';

/// The encrypted photos, voice messages and files of chats, those on their way,
/// and what the device has for them: microphone, speaker, file dialogs.
typedef ChatMedia = ({
  ChatImages images,
  ChatMediaSends sends,
  VoiceRecorder recorder,
  VoicePlayer player,
  ChatFilePicker filePicker,
  ChatFileSaver fileSaver,
  ChatVideoStage videoStage,
});

/// Builds the chat photos (flag `chat_media`) for the app's lifetime, where
/// the vault is supported: photos go only in encrypted chats.
///
/// - What an earlier launch did not send goes out when the vault opens, and
///   what waits goes on when the network ([onlineChanges]) or the app is back.
/// - Nothing of a user stays in memory once their vault is closed.
ChatMedia buildChatMedia({
  required ApiClient apiClient,
  required OnboardingBloc onboardingBloc,
  required VaultSession vaultSession,
  required CryptoEngine Function() engine,
  required EncryptedMessaging? conversations,
  required GroupChats groups,
  required Stream<bool> onlineChanges,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  final store = VaultChatMediaStore(vaultSession);
  final images = ChatImages(
    api: ChatImagesRepository(
      apiClient: apiClient,
      gate: buildServiceGate(
        onboardingBloc,
        kFeatureChatMedia,
        onUnexpectedError: onUnexpectedError,
      ),
      httpClient: http.Client(),
    ),
    engine: engine,
    store: store,
  );
  final sends = ChatMediaSends(
    images: images,
    store: store,
    deliver: (scope, localId, content) =>
        deliverChatMedia(conversations, groups, scope, localId, content),
    newId: const Uuid().v4,
    onUnexpectedError: onUnexpectedError,
  );
  final recorder = DeviceVoiceRecorder();
  final player = DeviceVoicePlayer();
  vaultSession.addVaultReadyHook((_) async => unawaited(sends.start()));
  vaultSession.status.addListener(() {
    if (vaultSession.status.value == VaultStatus.ready) return;
    sends.clearSession();
    unawaited(recorder.cancel());
    unawaited(player.stop());
  });
  // Both live as long as the app.
  onlineChanges.listen((online) {
    if (online) sends.wake();
  });
  AppLifecycleListener(onResume: sends.wake);
  return (
    images: images,
    sends: sends,
    recorder: recorder,
    player: player,
    filePicker: const DeviceChatFilePicker(),
    fileSaver: deviceChatFileSaver(),
    videoStage: deviceChatVideoStage(),
  );
}

/// Saves the message of an uploaded photo in its chat's outbox, under the
/// photo's own [localId]; throws [MediaSendRefused] when the chat says no.
Future<void> deliverChatMedia(
  EncryptedMessaging? conversations,
  GroupChats groups,
  ChatScope scope,
  String localId,
  pb.MessageContent content,
) async {
  if (scope.groupId case final groupId?) {
    return groups.sendMedia(
      groupId,
      localId,
      content.attachments.first,
      forwarded: content.forwarded,
      caption: content.text,
      replyTo: content.replyToMessageId,
    );
  }
  final outcome = await conversations?.send(
    to: ThreadRef.conversation(scope.conversationId!),
    localId: localId,
    text: content.text,
    attachment: content.attachments.first,
    forwarded: content.forwarded,
    replyToMessageId: content.replyToMessageId,
  );
  switch (outcome?.kind) {
    case SendOutcomeKind.queued:
      return;
    case SendOutcomeKind.refused:
      throw MediaSendRefused(outcome!.problem, outcome.error);
    // Never in plaintext.
    case SendOutcomeKind.notEncrypted || null:
      throw const MediaSendRefused(SendProblem.blocked);
  }
}
