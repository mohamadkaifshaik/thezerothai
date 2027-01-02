import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../domain/e2ee/conversation/thread_view.dart' show quoteOfEntry;
import '../../domain/e2ee/pipeline/encrypted_messaging.dart' show SendProblem;
import '../../domain/messaging_feature_gate.dart';
import '../e2ee/encryption_error_messages.dart';
import '../bloc/message_composer_cubit.dart';
import '../bloc/thread_cubit.dart';
import '../messaging_error_messages.dart';
import '../thread/attach_menu.dart';
import '../thread/chat_photo_sender.dart';
import '../thread/voice_composer.dart';
import '../thread_replies.dart';
import '../thread_screen.dart'
    show ThreadReadOnlyLine, kMessagingReadOnlyText, peerLabel;
import '../../domain/chat_images.dart';
import '../../domain/message_controls.dart';
import '../../domain/message_replies.dart';
import '../../../../core/theme/app_theme.dart';
import 'composer_banner.dart';
import 'message_input_bar.dart';
import 'messaging_access_builder.dart';

export 'message_input_bar.dart'
    show kMessageCounterThreshold, messageEnterSends;

/// The composer under a one-to-one conversation: the shared
/// [MessageInputBar] over a [MessageComposerCubit] (provided by
/// `ThreadScreen`), which keeps the draft in the outbox.
///
/// - Hidden when `messaging` is off for the caller (the server stays
///   authoritative; a send is refused there too).
/// - Enter sends and Shift+Enter adds a line on the web and desktop
///   ([messageEnterSends]); an Enter that confirms an IME composition is left
///   alone. On a phone Enter adds a line.
/// - Degraded (read-only) mode: a banner and Send is off. Any other failed
///   send shows its friendly text above the field until the next edit; the
///   failed bubble itself lives in the thread list.
/// - Typing and sending call `ThreadCubit.noteInput` through the cubit's
///   `onActivity`.
class MessageComposer extends StatefulWidget {
  const MessageComposer({super.key});

  /// Key of the text field.
  static const fieldKey = MessageInputBar.fieldKey;

  /// Key of the Send button.
  static const sendKey = MessageInputBar.sendKey;

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer> {
  late final TextEditingController _controller;

  final _focus = FocusNode(debugLabel: 'message composer');

  late final ChatPhotoSender _photo = ChatPhotoSender()
    ..addListener(() => setState(() {}));

  Future<void> _attach(List<ChatAttachChoice> choices) async {
    final cubit = context.read<MessageComposerCubit>();
    final id = cubit.conversationId;
    if (id == null || !cubit.canSendPhoto) return;
    await _photo.attach(
      context,
      ChatScope.conversation(id),
      choices,
      words: () => cubit.photoWords,
      taken: cubit.photoTaken,
    );
  }

  late final VoiceComposer _voice = VoiceComposer();

  void _sendVoice() {
    final cubit = context.read<MessageComposerCubit>();
    final id = cubit.conversationId;
    if (id == null) return;
    final replyTo = cubit.photoWords.replyTo;
    unawaited(
      sendVoice(
        context,
        _voice,
        ChatScope.conversation(id),
        replyTo: replyTo,
        sent: () => cubit.photoTaken((caption: '', replyTo: replyTo)),
      ),
    );
  }

  /// The message whose text the field holds, when it is an edit.
  String? _editing;

  static String _shown(MessageComposerState state) =>
      state.edit?.typed.text ?? state.draft.text;

  void _show(String text) => _controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  @override
  void initState() {
    super.initState();
    // Starts from the draft the outbox kept for this thread.
    _controller = TextEditingController(
      text: _shown(context.read<MessageComposerCubit>().state),
    );
    _editing = context.read<MessageComposerCubit>().state.edit?.messageId;
  }

  @override
  void dispose() {
    _photo.dispose();
    _voice.dispose();
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final cubit = context.read<MessageComposerCubit>();
    if (cubit.state.edit != null) {
      unawaited(cubit.saveEdit());
      return;
    }
    if (!cubit.state.canSend) return;
    final sending = cubit.send();
    // Clear immediately for instant optimistic feedback; if an encrypted send
    // is refused, the listener in [_composer] restores the draft text.
    _controller.clear();
    unawaited(sending);
  }

  @override
  Widget build(BuildContext context) {
    // No field without `messaging` for this caller; read-only Messages
    // says so in one line, hidden Messages shows nothing.
    return MessagingAccessBuilder(
      builder: (context, access) => switch (access) {
        MessagingAccess.full => _composer(context),
        MessagingAccess.readOnly => const ThreadReadOnlyLine(
          text: kMessagingReadOnlyText,
        ),
        MessagingAccess.hidden => const SizedBox.shrink(),
      },
    );
  }

  Widget _composer(BuildContext context) {
    final encrypted = context.select(
      (ThreadCubit? thread) => thread?.state.encrypted ?? false,
    );
    final cubit = context.read<MessageComposerCubit>();
    return BlocListener<MessageComposerCubit, MessageComposerState>(
      listenWhen: (a, b) =>
          b.edit?.messageId != _editing ||
          (b.edit == null &&
              ((b.draft.text.isEmpty && a.draft.text.isNotEmpty) ||
                  (b.draft.text.isNotEmpty &&
                      a.draft.text.isEmpty &&
                      _controller.text.isEmpty))),
      listener: (context, state) {
        final editing = state.edit?.messageId;
        if (editing != _editing) {
          // An edit begins with the message's text and gives the field back to
          // the draft.
          _editing = editing;
          _show(_shown(state));
        } else if (state.draft.text.isEmpty) {
          if (_controller.text.isNotEmpty) _controller.clear();
        } else if (_controller.text.isEmpty) {
          _show(state.draft.text);
        }
      },
      child: BlocConsumer<MessageComposerCubit, MessageComposerState>(
        listenWhen: (a, b) => a.focusTurn != b.focusTurn,
        listener: (context, _) => _focus.requestFocus(),
        builder: (context, state) {
          final error = state.error;
          final replying = _replying(context, state.replyToMessageId);
          final choices = encrypted
              ? watchAttachChoices(context)
              : const <ChatAttachChoice>[];
          final edit = state.edit;
          return MessageInputBar(
            onAttach: choices.isNotEmpty && edit == null && cubit.canSendPhoto
                ? () => unawaited(_attach(choices))
                : null,
            attachPhotosOnly: choices.length < 2,
            attachBusy: _photo.busy,
            // One that runs stays when the chat stops taking messages.
            voice:
                _voice.stage != VoiceStage.idle ||
                    (encrypted &&
                        edit == null &&
                        cubit.canSendPhoto &&
                        watchVoiceRecording(context))
                ? _voice
                : null,
            voiceChat: switch (cubit.conversationId) {
              null => null,
              final id => ChatScope.conversation(id),
            },
            onSendVoice: _sendVoice,
            controller: _controller,
            editing: edit?.messageId,
            focusNode: _focus,
            onEscape: edit != null
                ? cubit.cancelEdit
                : replying != null
                ? cubit.cancelReply
                : null,
            draft: edit?.typed ?? state.draft,
            onChanged: edit == null ? cubit.textChanged : cubit.editChanged,
            onSubmit: (edit?.canSave ?? state.canSend) ? _submit : null,
            busy: edit?.saving ?? false,
            sendTooltip: edit == null ? null : kSaveEditLabel,
            sendIcon: edit == null ? null : DzIcons.check,
            hintText: encrypted ? 'Encrypted message' : 'Message',
            header: [
              if (_photo.preparing) PreparingVideoLine(onCancel: _photo.cancel),
              if (edit != null && edit.problem.isNotEmpty)
                MessageInputErrorLine(text: edit.problem)
              else if (state.degraded)
                AppNoticeBanner(
                  message: messagingErrorMessage(
                    const DegradedModeException(''),
                  ),
                )
              else if (error != null)
                MessageInputErrorLine(text: messagingErrorMessage(error))
              else if (_photo.error case final photoError?)
                MessageInputErrorLine(text: photoError)
              else if (state.refusedProblem != SendProblem.none)
                _RefusalLine(
                  problem: state.refusedProblem,
                  vaultBlocked: state.refusedVaultBlocked,
                ),
              if (edit != null)
                ComposerBanner(
                  title: kEditingMessageTitle,
                  text: edit.original,
                  color: context.appColors.accentText,
                  onClose: cubit.cancelEdit,
                )
              else if (replying != null)
                ComposerBanner(
                  title: replying.title,
                  text: replying.text,
                  color: context.appColors.accentText,
                  onClose: cubit.cancelReply,
                ),
            ],
          );
        },
      ),
    );
  }

  /// The banner of a reply to [messageId], read from the thread each time: an
  /// original that is deleted or disappears takes the banner with it.
  static ({String title, String text})? _replying(
    BuildContext context,
    String messageId,
  ) {
    final thread = context.select((ThreadCubit? t) {
      final target = replyTarget(t?.state.entries ?? const [], messageId);
      return target == null
          ? null
          : (target: target, peer: t!.state.conversation?.peer);
    });
    if (thread == null) return null;
    final name = peerLabel(thread.peer);
    final lines = replyLines(quoteOfEntry(thread.target), peerName: name);
    return (
      title: thread.target.mine ? kReplyingToYourself : replyingTo(name),
      text: lines.text,
    );
  }
}

/// The reason the encrypted port refused a send before saving it. A blocked
/// send says the vault is not open only when the status said so at the time of
/// the refusal (`EncryptionStatus.vaultNotOpen`, frozen by the cubit in
/// [MessageComposerState.refusedVaultBlocked]); with no status cubit it does
/// not. The composer may be re-parented while the status banner comes and goes,
/// so the answer cannot live in this widget.
class _RefusalLine extends StatelessWidget {
  const _RefusalLine({required this.problem, required this.vaultBlocked});

  final SendProblem problem;
  final bool vaultBlocked;

  @override
  Widget build(BuildContext context) {
    final title = composerRefusalText(
      problem,
      null,
      vaultBlocked: vaultBlocked,
    );
    // Plan 6 Task 1.B: a refusal with a body (the peer cannot receive yet,
    // sending paused under `e2ee_required`) shows it under the title.
    final detail = composerRefusalDetail(problem);
    if (detail == null) return MessageInputErrorLine(text: title);
    // One live region for both lines (code review Minor 4): a screen reader
    // announces the refusal once, title and body together.
    return Semantics(
      liveRegion: true,
      child: MergeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MessageInputErrorLine(text: title, announced: false),
            MessageInputErrorLine(text: detail, announced: false),
          ],
        ),
      ),
    );
  }
}
