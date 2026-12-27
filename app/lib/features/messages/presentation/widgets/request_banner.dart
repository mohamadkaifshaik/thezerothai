import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'not_encrypted_note.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// Messages a sender may send to a request before the recipient accepts it
/// (`MESSAGES_REQUEST_MAX_UNANSWERED`). Copy only: the server
/// enforces the cap (`LIMIT_REACHED request_unanswered`).
const kMessageRequestMaxUnanswered = 3;

/// The toast after a request was deleted, as the "Conversation
/// deleted". Accept has none in the thread: the composer appearing is the
/// answer.
const kRequestDeletedText = 'Request deleted';

/// What the "Delete this request?" dialog says (founder-approved wording): the
/// sender is not told, and a sender who can still send may message again.
const kDeleteRequestDetail =
    "They won't be told. If they still can, they may message you again.";

/// Asks before a request is deleted.
Future<bool> confirmDeleteRequest(BuildContext context) => showAppAlertConfirm(
  context,
  title: 'Delete this request?',
  message: kDeleteRequestDetail,
  confirmLabel: 'Delete',
  destructive: true,
);

/// The sender's line on a request nobody has accepted yet.
const kSentRequestText =
    'Waiting for them to accept. You can send up to '
    '$kMessageRequestMaxUnanswered messages.';

/// A request the caller received and has not accepted: it sits in the
/// REQUESTS folder. The caller gets the banner, not a composer.
bool isReceivedRequest(pb.Conversation conversation) =>
    conversation.state == ConversationState.CONVERSATION_STATE_REQUEST &&
    conversation.folder == Folder.FOLDER_REQUESTS;

/// A request the caller sent and the peer has not accepted: it stays in the
/// caller's INBOX. A header with no folder is neither (nothing is guessed).
/// With `can_reply` false (blocked, or the peer's account is gone) the thread
/// is read-only and nothing is waited for, so it is not a pending request
/// either.
bool isSentRequest(pb.Conversation conversation) =>
    conversation.state == ConversationState.CONVERSATION_STATE_REQUEST &&
    conversation.folder == Folder.FOLDER_INBOX &&
    conversation.canReply;

/// What the request banner can ask of the conversation screen. The
/// screen owns the confirmations, the calls and the snackbars; the banner only
/// draws buttons.
class ThreadRequestActions {
  const ThreadRequestActions({
    required this.accept,
    required this.delete,
    this.block,
    this.report,
    this.accepting = false,
    this.deleting = false,
    this.blocking = false,
    this.notEncrypted = true,
  });

  /// Says that messages here are not encrypted; left out where they are, or
  /// where it is not known.
  final bool notEncrypted;

  /// Null hides Accept (read-only Messages cannot accept; Delete, Block
  /// and the info menu's Report stay).
  final VoidCallback? accept;
  final VoidCallback delete;

  /// Null hides Block (the `graph` flag is off for the caller). While a block
  /// runs ([blocking]) it stays visible and, like the others, off.
  final VoidCallback? block;

  /// Null hides Report.
  final VoidCallback? report;

  /// AcceptMessageRequest is in flight.
  final bool accepting;

  /// DeleteConversation is in flight.
  final bool deleting;

  /// The block flow (confirmation, then the graph call) is running.
  final bool blocking;

  bool get busy => accepting || deleting || blocking;
}

/// The `ThreadScreen.bannerBuilder` the router passes: the received-request
/// banner, the sender's waiting note, or nothing.
Widget? buildRequestBanner(
  BuildContext context,
  pb.Conversation conversation,
  ThreadRequestActions actions,
) {
  if (isReceivedRequest(conversation)) {
    return RequestBanner(
      peerName: requestPeerName(
        conversation.peer.displayName,
        conversation.peer.handle,
      ),
      actions: actions,
      notEncrypted: actions.notEncrypted,
    );
  }
  if (isSentRequest(conversation)) return const SentRequestNote();
  return null;
}

/// The name a request line uses: the display name, else `@handle`.
String requestPeerName(String displayName, String handle) =>
    displayName.isNotEmpty ? displayName : '@$handle';

/// Under a request, in place of the composer: what Accept does, and Accept,
/// Delete and "Block or report".
///
/// - While one of them runs all are off, and Accept shows a spinner, labelled
///   "Accepting" for assistive technology. Nothing is retried by itself.
/// - A live region, so the banner is announced when it appears.
class RequestBanner extends StatelessWidget {
  const RequestBanner({
    super.key,
    required this.peerName,
    required this.actions,
    this.notEncrypted = true,
  });

  final String peerName;

  final ThreadRequestActions actions;
  final bool notEncrypted;

  static const acceptKey = ValueKey('request-accept');
  static const deleteKey = ValueKey('request-delete');
  static const blockKey = ValueKey('request-block');

  /// The way to be rid of the person: what of blocking and reporting is on
  /// offer, one behind the other when both are.
  (String, void Function(BuildContext context))? get _away =>
      switch ((actions.block, actions.report)) {
        (final block?, final report?) => (
          'Block or report',
          (context) => unawaited(_choose(context, block, report)),
        ),
        (final block?, null) => ('Block', (_) => block()),
        (null, final report?) => ('Report', (_) => report()),
        (null, null) => null,
      };

  Future<void> _choose(
    BuildContext context,
    VoidCallback block,
    VoidCallback report,
  ) async {
    final run = await showAppSheet<VoidCallback>(
      context: context,
      semanticLabel: 'Block or report',
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetOptionRow(
            icon: DzIcons.ban,
            label: 'Block $peerName',
            onTap: () => Navigator.pop(context, block),
          ),
          SheetOptionRow(
            icon: DzIcons.flag,
            label: 'Report $peerName',
            onTap: () => Navigator.pop(context, report),
          ),
        ],
      ),
    );
    run?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = actions.busy;
    return Container(
      width: double.infinity,
      padding: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
          ? const EdgeInsets.all(AppSpacing.md)
          : const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      // At large text it scrolls before it takes the messages' room.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height / 2,
      ),
      child: SingleChildScrollView(
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Accept to reply. $peerName won’t see that you’ve read this '
                'until you do.',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: AppFontSize.body,
                  height: 21 / 15,
                  fontWeight: AppTypeTokens.weightLabel,
                ),
              ),
              if (notEncrypted) ...[
                const SizedBox(height: AppSpacing.xs),
                const NotEncryptedNote(),
              ],
              const SizedBox(height: AppSpacing.smd),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (actions.accept != null)
                    AppPillButton(
                      key: acceptKey,
                      label: 'Accept',
                      busy: actions.accepting,
                      busySemanticsLabel: 'Accepting',
                      onPressed: busy ? null : actions.accept,
                    ),
                  AppPillButton(
                    key: deleteKey,
                    label: 'Delete',
                    variant: AppButtonVariant.outline,
                    onPressed: busy ? null : actions.delete,
                  ),
                  if (_away case (final label, final run)?)
                    AppPillButton(
                      key: blockKey,
                      label: label,
                      variant: AppButtonVariant.text,
                      onPressed: busy ? null : () => run(context),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Waiting for them to accept. You can send up to 3 messages." above the
/// composer of a request the caller sent.
class SentRequestNote extends StatelessWidget {
  const SentRequestNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: Text(
          kSentRequestText,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Whether the links of [message] may be tapped (L-9): not while the
/// conversation is still a REQUEST and the message is the peer's. A stranger's
/// link is the phishing channel, so it shows as plain text until the request is
/// accepted. The caller's own messages are never held back; with no header yet
/// the answer is no (nothing is trusted before we know).
bool messageLinksEnabled(pb.Conversation? conversation, pb.Message message) =>
    message.fromSelf ||
    (conversation != null &&
        conversation.state != ConversationState.CONVERSATION_STATE_REQUEST);
