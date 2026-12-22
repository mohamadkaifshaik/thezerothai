import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../posts/domain/post_text_rules.dart';
import '../../data/message_outbox.dart';
import '../../data/messaging_repository.dart';
import '../../domain/chat_images.dart'
    show kPhotosEncryptedOnly, photoCaptionOf;
import '../../domain/message_replies.dart' show kRepliesEncryptedOnly;
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../domain/message_text_rules.dart';
import '../messaging_error_messages.dart' show kComposerOwnRefusal;

export '../../data/message_outbox.dart' show OutgoingMessage, OutgoingStatus;

/// An own message being changed in the field. The draft of the next message is
/// kept aside meanwhile ([MessageComposerState.draft], which the outbox keeps):
/// what is typed here is never saved as one. Holds readable text: no
/// `toString`.
@immutable
class MessageEdit {
  const MessageEdit({
    required this.messageId,
    required this.original,
    required this.typed,
    required this.unchanged,
    this.saving = false,
    this.problem = '',
  });

  final String messageId;

  /// What the message says now.
  final String original;

  /// The reading of what is in the field.
  final PostDraft typed;

  /// [original] as it would be sent.
  final String unchanged;

  final bool saving;

  /// Why the last save was refused, until the next change ('': it was not).
  final String problem;

  bool get canSave => typed.canPost && !saving && typed.text != unchanged;

  MessageEdit _with({PostDraft? typed, bool saving = false, String? problem}) =>
      MessageEdit(
        messageId: messageId,
        original: original,
        typed: typed ?? this.typed,
        unchanged: unchanged,
        saving: saving,
        problem: problem ?? '',
      );
}

const Object _keep = Object();

@immutable
class MessageComposerState {
  const MessageComposerState({
    required this.draft,
    this.outgoing = const [],
    this.error,
    this.degraded = false,
    this.cannotMessage = false,
    this.refusedProblem = SendProblem.none,
    this.refusedVaultBlocked = false,
    this.sendPending = false,
    this.replyToMessageId = '',
    this.focusTurn = 0,
    this.edit,
  });

  /// The D9 reading of what is typed (the same rules as posts).
  final PostDraft draft;

  /// Messages sent from this screen, oldest first.
  final List<OutgoingMessage> outgoing;

  /// The last failed send's error, shown once above the field and cleared by
  /// the next edit or send.
  final AppException? error;

  /// The last send was refused by the degraded (read-only) mode: the banner
  /// shows and Send stays off until the user taps a "Not sent" bubble.
  final bool degraded;

  /// A send was refused with CANNOT_MESSAGE (also reported through
  /// [MessageComposerCubit.onCannotMessage]); a draft thread turns
  /// read-only on it.
  final bool cannotMessage;

  /// The send of an encrypted port is a refusal the port gave before saving
  /// the text (nothing was sent): the text stays in the field and the reason
  /// shows above it. Cleared like [error].
  final SendProblem refusedProblem;

  /// Whether the vault on this device was not open at the time of the refusal
  /// (decided once, with [refusedProblem], and cleared with it).
  final bool refusedVaultBlocked;

  /// A send through the encrypted port is awaiting its answer (a device lookup
  /// and, when encryption starts, a claim). It is the composer's normal sending
  /// state, with no row: the text stays in the field until the answer.
  final bool sendPending;

  /// The message the next send replies to ('' for none). Its id only: what it
  /// says is read from the thread, so no readable text is kept here.
  final String replyToMessageId;

  /// Counts [MessageComposerCubit.startReply] and
  /// [MessageComposerCubit.startEdit]: each one moves the focus to the field,
  /// one for the same message too.
  final int focusTurn;

  /// The message being changed in the field, or null.
  final MessageEdit? edit;

  bool get isSending =>
      sendPending || outgoing.any((m) => m.status == OutgoingStatus.sending);

  /// One send at a time keeps the order; the field itself stays editable.
  bool get canSend => draft.canPost && !isSending && !degraded;

  MessageComposerState copyWith({
    PostDraft? draft,
    List<OutgoingMessage>? outgoing,
    AppException? error,
    bool? degraded,
    bool? cannotMessage,
    SendProblem? refusedProblem,
    bool? refusedVaultBlocked,
    bool? sendPending,
    String? replyToMessageId,
    int? focusTurn,
    Object? edit = _keep,
    bool clearError = false,
  }) => MessageComposerState(
    draft: draft ?? this.draft,
    outgoing: outgoing ?? this.outgoing,
    error: clearError ? null : (error ?? this.error),
    degraded: degraded ?? this.degraded,
    cannotMessage: cannotMessage ?? this.cannotMessage,
    refusedProblem: clearError
        ? (refusedProblem ?? SendProblem.none)
        : (refusedProblem ?? this.refusedProblem),
    refusedVaultBlocked: clearError
        ? (refusedVaultBlocked ?? false)
        : (refusedVaultBlocked ?? this.refusedVaultBlocked),
    sendPending: sendPending ?? this.sendPending,
    replyToMessageId: replyToMessageId ?? this.replyToMessageId,
    focusTurn: focusTurn ?? this.focusTurn,
    edit: identical(edit, _keep) ? this.edit : edit as MessageEdit?,
  );
}

/// Drives the conversation composer: the live D9
/// reading of the draft ([analyzePostDraft], no second validator), the
/// optimistic bubble, and one idempotency key per intent.
///
/// Mirrors the intent rules of `ComposerCubit`: the key is generated at the
/// first send of a text and reused by every retry of it (a dropped response
/// can never create a second message, the server answers the stored one), also
/// after an edit-and-revert; a different text gets its own key (the server
/// would answer IDEMPOTENCY_KEY_REUSED for a different body) and a text's key
/// is dropped once its message succeeded. Least recently used, bounded.
///
/// - A failed send stays as a "Not sent" row and the text is not put back in
///   the field; [retry] resends it with the same key. Nothing retries by
///   itself.
/// - CANNOT_MESSAGE is not retryable: the row is dropped and [onCannotMessage]
///   turns the thread read-only.
/// - [DegradedModeException] sets [MessageComposerState.degraded]: Send is off
///   until the user taps a "Not sent" row ([retry]).
/// - [onActivity] (typing, sending) keeps the thread's poller hot; [onSent]
///   lets the thread read the cache back before the row is dropped.
///
/// Draft mode: with [recipientUserId] and no [conversationId] the
/// first send names the recipient (`recipient_user_id`); the server opens (or
/// continues) the 1:1 conversation and the cubit then sends to the id it
/// returned and calls [onConversationCreated] once, so the screen can switch
/// to `/messages/<id>`. A retry before that reuses the same key and the same
/// recipient.
///
/// The text of a message is never logged or reported.
class MessageComposerCubit extends Cubit<MessageComposerState> {
  MessageComposerCubit({
    required MessagingRepository repository,
    String? conversationId,
    this.recipientUserId,
    this.recipient,
    EncryptedMessaging? encrypted,
    bool Function()? vaultNotOpen,
    required bool Function() encryptionRequired,
    bool Function()? encryptedChat,
    bool Function(String messageId)? replyable,
    this.onConversationCreated,
    this.onActivity,
    this.onSent,
    this.onCannotMessage,
    this.onUnexpectedError,
    required MessageOutbox outbox,
    Uuid? uuid,
  }) : assert(
         (conversationId == null) != (recipientUserId == null),
         'Exactly one of conversationId and recipientUserId',
       ),
       assert(
         recipient == null || recipient.userId == recipientUserId,
         'recipient is the snapshot of recipientUserId',
       ),
       _repository = repository,
       _encrypted = encrypted,
       _vaultNotOpen = vaultNotOpen,
       _encryptionRequired = encryptionRequired,
       _encryptedChat = encryptedChat,
       _replyable = replyable,
       _conversationId = conversationId,
       _uuid = uuid ?? const Uuid(),
       _outbox = outbox.lease(),
       super(
         _restore(
           outbox.lease(),
           conversationId ?? MessageOutbox.draftScope(recipientUserId!),
           encrypted: encrypted != null && (encryptedChat?.call() ?? false),
         ),
       ) {
    _outbox.restored.addListener(_onRestored);
  }

  static MessageComposerState _restore(
    OutboxLease outbox,
    String scope, {
    required bool encrypted,
  }) {
    return MessageComposerState(
      draft: analyzeMessageDraft(outbox.draftOf(scope), encrypted: encrypted),
      outgoing: outbox.rowsOf(scope),
    );
  }

  final OutboxLease _outbox;

  /// The vault opened after this screen did, and brought back what an earlier
  /// launch left here. The outbox restores nothing over what was typed since.
  void _onRestored() {
    if (isClosed || state.sendPending) return;
    final draft = _outbox.draftOf(_scope);
    final rows = _outbox.rowsOf(_scope);
    if (state.draft.text.isNotEmpty || state.outgoing.isNotEmpty) return;
    if (draft.isEmpty && rows.isEmpty) return;
    emit(state.copyWith(draft: _analyze(draft), outgoing: rows));
  }

  @override
  Future<void> close() {
    _outbox.restored.removeListener(_onRestored);
    return super.close();
  }

  String get _scope =>
      _conversationId ?? MessageOutbox.draftScope(recipientUserId!);

  @override
  void onChange(Change<MessageComposerState> change) {
    super.onChange(change);
    // Write-through: what the screen shows is what survives the screen.
    _outbox.save(
      _scope,
      draft: change.nextState.draft.text,
      rows: change.nextState.outgoing,
    );
  }

  final MessagingRepository _repository;

  /// The conversation sent to; null in draft mode until the first send
  /// created it.
  String? _conversationId;

  /// The conversation sent to, null while this is still a draft.
  String? get conversationId => _conversationId;

  /// The person a draft thread writes to (draft mode only).
  final String? recipientUserId;

  /// Draft mode: the person's snapshot (second re-read R1). With a port the
  /// person is addressed only as `ThreadRef.recipientOf(recipient)`; a draft
  /// composer with a port and no snapshot sends nothing.
  final common.AuthorSnapshot? recipient;

  /// The encrypted messaging port, or null: then every path is today's.
  final EncryptedMessaging? _encrypted;

  /// Whether the status says the vault on this device is not open, asked once
  /// when a blocked refusal arrives (null: never).
  final bool Function()? _vaultNotOpen;

  /// Plan 6 Task 1.B: whether a plaintext send must be refused under
  /// `e2ee_required`, read live at each send. Required, so no construction
  /// can forget it; production passes `e2eeRequiredOf` (fails closed while
  /// the flag set is not known). While it answers true no plaintext
  /// `SendMessage` is made from this composer ([_plaintextRefused]).
  final bool Function() _encryptionRequired;

  /// Whether this chat is end-to-end encrypted (read at each keystroke):
  /// its drafts take up to 4,000 characters ([analyzeMessageDraft]).
  final bool Function()? _encryptedChat;

  /// Whether the thread still shows a message to reply to, asked at each send
  /// (null: never): a reply to a message that is gone goes out as an ordinary
  /// one.
  final bool Function(String messageId)? _replyable;

  /// The next send replies to [messageId]. Nothing without a port: only an
  /// encrypted message can say what it replies to.
  void startReply(String messageId) {
    if (_encrypted == null) return;
    emit(
      state.copyWith(
        replyToMessageId: messageId,
        focusTurn: state.focusTurn + 1,
        edit: null,
      ),
    );
    onActivity?.call();
  }

  void cancelReply() {
    if (state.replyToMessageId.isEmpty) return;
    emit(state.copyWith(replyToMessageId: ''));
  }

  Future<String?> Function(String text)? _saveEdit;

  /// The field changes the own message [messageId], which says [text], instead
  /// of writing a new one. [encrypted] is how the message was sent: its limits.
  ///
  /// [save] sends the new text and answers why that was refused, in words for
  /// the person, or null once it is done.
  void startEdit(
    String messageId,
    String text, {
    required bool encrypted,
    required Future<String?> Function(String text) save,
  }) {
    if (state.edit?.messageId == messageId) {
      // It is being changed already: what is typed stays.
      emit(state.copyWith(focusTurn: state.focusTurn + 1));
      return;
    }
    final now = analyzeMessageDraft(text, encrypted: encrypted);
    _saveEdit = save;
    _editEncrypted = encrypted;
    emit(
      state.copyWith(
        edit: MessageEdit(
          messageId: messageId,
          original: text,
          typed: now,
          unchanged: now.text,
        ),
        replyToMessageId: '',
        focusTurn: state.focusTurn + 1,
      ),
    );
    onActivity?.call();
  }

  bool _editEncrypted = false;

  /// The person typed in the field of an edit.
  void editChanged(String raw) {
    final edit = state.edit;
    if (edit == null) return;
    emit(
      state.copyWith(
        edit: edit._with(
          typed: analyzeMessageDraft(raw, encrypted: _editEncrypted),
          saving: edit.saving,
        ),
      ),
    );
    onActivity?.call();
  }

  /// Leaves the edit: the message stays as it is, the draft comes back.
  void cancelEdit() {
    if (state.edit == null) return;
    _saveEdit = null;
    emit(state.copyWith(edit: null));
  }

  /// Sends the changed text. Refused, it stays in the field with the reason.
  Future<void> saveEdit() async {
    final edit = state.edit;
    final save = _saveEdit;
    if (edit == null || save == null || !edit.canSave) return;
    emit(state.copyWith(edit: edit._with(saving: true)));
    onActivity?.call();
    String? problem;
    try {
      problem = await save(edit.typed.text);
    } on Object catch (_, stack) {
      // Never the thrown object: an ArgumentError can carry what was typed.
      onUnexpectedError?.call(StateError('editMessage'), stack);
      problem = 'Something went wrong.';
    }
    // Left, or another message's edit, meanwhile.
    if (isClosed || !identical(_saveEdit, save) || state.edit == null) return;
    if (problem == null) _saveEdit = null;
    emit(
      state.copyWith(
        edit: problem == null ? null : state.edit!._with(problem: problem),
      ),
    );
  }

  String _replyNow() {
    final id = state.replyToMessageId;
    return id.isNotEmpty && (_replyable?.call(id) ?? false) ? id : '';
  }

  PostDraft _analyze(String raw) => analyzeMessageDraft(
    raw,
    encrypted: _encrypted != null && (_encryptedChat?.call() ?? false),
  );

  /// Whether sends go through the encrypted port (the field then keeps the
  /// text until the port answers).
  bool get hasPort => _encrypted != null;

  /// Draft mode: called once with the id of the conversation the first send
  /// created.
  final void Function(String conversationId)? onConversationCreated;
  final VoidCallback? onActivity;
  final Future<void> Function()? onSent;
  final VoidCallback? onCannotMessage;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;
  final Uuid _uuid;

  /// The key the next send of [text] would use, for tests and diagnostics.
  @visibleForTesting
  String? keyFor(String text) => _outbox.peekKey(_scope, text);

  /// The user typed: re-read the draft and forget the last error.
  void textChanged(String raw) {
    // A port refusal for degraded mode leaves no row to tap: the next edit
    // lifts the hold. With a failed row, only tapping it does.
    final liftDegraded =
        _encrypted != null &&
        state.degraded &&
        !state.outgoing.any((m) => m.status == OutgoingStatus.failed);
    emit(
      state.copyWith(
        draft: _analyze(raw),
        degraded: liftDegraded ? false : null,
        clearError: true,
      ),
    );
    onActivity?.call();
  }

  String _keyFor(String text) => _outbox.keyFor(_scope, text, create: _uuid.v4);

  /// Sends the draft: the optimistic row and an empty draft appear in the
  /// same turn. No-op unless [MessageComposerState.canSend].
  Future<void> send() async {
    if (!state.canSend) return;
    final text = state.draft.text;
    final key = _keyFor(text);
    final port = _encrypted;
    if (port != null) {
      await _sendThroughPort(port, key, text, replyTo: _replyNow());
      return;
    }
    await _sendPlain(key, text);
  }

  /// Today's send: the optimistic row and an empty draft in the same turn,
  /// then `SendMessage` with [key]. Under `e2ee_required` nothing: the text
  /// stays in the field and the refusal shows above it.
  Future<void> _sendPlain(String key, String text) async {
    if (_plaintextRefused(key)) return;
    emit(
      state.copyWith(
        // Anything typed while a port lookup was pending stays in the field.
        draft: state.draft.text == text ? analyzePostDraft('') : null,
        outgoing: [
          for (final m in state.outgoing)
            if (m.localId != key) m,
          OutgoingMessage(
            localId: key,
            text: text,
            status: OutgoingStatus.sending,
          ),
        ],
        clearError: true,
      ),
    );
    onActivity?.call();
    await _deliver(key, text);
  }

  /// With a port: the row id is the key of today's send; the port saves the
  /// text on this device and sends when it may. While it answers the composer
  /// is in its sending state and the text stays in the field. The text is
  /// never reported.
  ///
  /// [retried] is the failed row being retried: it shows as sending while the
  /// port answers and is restored on a refusal or a throw, it keeps its place,
  /// and the field is left alone.
  ///
  /// [replyTo] is the message it replies to; a refusal or a throw gives it back
  /// with the text.
  Future<void> _sendThroughPort(
    EncryptedMessaging port,
    String key,
    String text, {
    required String replyTo,
    OutgoingMessage? retried,
  }) async {
    final id = _conversationId;
    final person = recipient;
    final ThreadRef? to = id != null
        ? ThreadRef.conversation(id)
        : (person == null ? null : ThreadRef.recipientOf(person));
    if (to == null) {
      // A draft with a port and no snapshot of the person: a programming
      // error. Nothing goes out, least of all in plaintext.
      emit(
        state.copyWith(refusedProblem: SendProblem.blocked, clearError: true),
      );
      return;
    }
    emit(
      state.copyWith(
        sendPending: true,
        // Instant optimistic clear + local "Sending…" bubble on tap; restored
        // below if the port immediately refuses or throws.
        draft: retried == null && state.draft.text == text
            ? analyzePostDraft('')
            : null,
        outgoing: retried == null
            ? [
                for (final m in state.outgoing)
                  if (m.localId != key) m,
                OutgoingMessage(
                  localId: key,
                  text: text,
                  status: OutgoingStatus.sending,
                  replyToMessageId: replyTo,
                ),
              ]
            : _replace(
                key,
                retried.copyWith(
                  status: OutgoingStatus.sending,
                  clearError: true,
                ),
              ),
        replyToMessageId: retried == null ? '' : null,
        clearError: true,
      ),
    );
    onActivity?.call();
    // The reply comes back with the text, not over one begun meanwhile.
    String? replyBack() =>
        retried == null && replyTo.isNotEmpty && state.replyToMessageId.isEmpty
        ? replyTo
        : null;
    final SendOutcome outcome;
    try {
      outcome = await port.send(
        to: to,
        localId: key,
        text: text,
        replyToMessageId: replyTo,
      );
    } on Object catch (error, stack) {
      // Never the thrown object: an ArgumentError can carry what was typed.
      onUnexpectedError?.call(StateError('send'), stack);
      if (isClosed) {
        if (retried == null) {
          _outbox.save(
            _scope,
            draft: state.draft.text.isEmpty ? text : state.draft.text,
            rows: _replace(key, null),
          );
        } else {
          _keepFailed(
            key,
            retried,
            error: error is ArgumentError
                ? const ValidationException('That message cannot be sent.')
                : null,
          );
        }
        return;
      }
      emit(
        state.copyWith(
          sendPending: false,
          draft: retried == null && state.draft.text.isEmpty
              ? _analyze(text)
              : null,
          outgoing: retried == null
              ? _replace(key, null)
              : _replace(key, retried),
          replyToMessageId: replyBack(),
          error: error is ArgumentError
              ? const ValidationException('That message cannot be sent.')
              : const UnknownApiException('Something went wrong.'),
        ),
      );
      return;
    }
    if (isClosed) {
      // The screen is gone. Only a saved text must not come back as a draft.
      switch (outcome.kind) {
        case SendOutcomeKind.queued:
          _outbox
            ..forgetKey(_scope, text)
            ..save(
              _scope,
              draft: retried == null && state.draft.text == text
                  ? ''
                  : state.draft.text,
              rows: _replace(key, null),
            );
        case SendOutcomeKind.refused:
          final error = outcome.error;
          if (error is CannotMessageException) {
            _outbox
              ..forgetKey(_scope, text)
              ..removeRow(_scope, key);
          } else if (retried == null) {
            _outbox.save(
              _scope,
              draft: state.draft.text.isEmpty ? text : state.draft.text,
              rows: _replace(key, null),
            );
          } else {
            _keepFailed(key, retried, error: error);
          }
        case SendOutcomeKind.notEncrypted:
          if (retried == null) {
            _outbox.save(
              _scope,
              draft: state.draft.text.isEmpty ? text : state.draft.text,
              rows: _replace(key, null),
            );
          } else {
            _keepFailed(key, retried);
          }
      }
      return;
    }
    switch (outcome.kind) {
      case SendOutcomeKind.queued:
        _outbox.forgetKey(_scope, text);
        emit(
          state.copyWith(
            sendPending: false,
            draft: retried == null && state.draft.text == text
                ? analyzePostDraft('')
                : null,
            // A retried row now lives in the port's thread.
            outgoing: state.outgoing.any((m) => m.localId == key)
                ? _replace(key, null)
                : null,
          ),
        );
        onActivity?.call();
        final created = outcome.conversationId;
        if (created != null) conversationKnown(created);
      case SendOutcomeKind.notEncrypted:
        // Plan 6 Task 1.B: the port never answers this under required; if
        // it did, nothing goes out in plaintext and the optimistic/retried
        // row becomes failed via `_refuseUnderRequired`.
        if (_plaintextRefused(key, retried: retried)) return;
        if (replyTo.isNotEmpty) {
          // A plaintext message has no place for it: nothing goes out as
          // something else than what was written.
          emit(
            state.copyWith(
              sendPending: false,
              draft: retried == null && state.draft.text.isEmpty
                  ? _analyze(text)
                  : null,
              outgoing: _replace(key, retried),
              replyToMessageId: replyBack(),
              error: const ValidationException(
                kRepliesEncryptedOnly,
                field: kComposerOwnRefusal,
              ),
            ),
          );
          return;
        }
        if (!fitsPlaintextMessage(text)) {
          // Longer than a plaintext chat takes (the chat was thought
          // encrypted): nothing goes out; the text comes back to the field.
          emit(
            state.copyWith(
              sendPending: false,
              draft: retried == null && state.draft.text.isEmpty
                  ? analyzePostDraft(text)
                  : null,
              outgoing: _replace(key, null),
              error: const ValidationException(
                kMessageTooLongForPlaintext,
                field: kComposerOwnRefusal,
              ),
            ),
          );
          return;
        }
        emit(state.copyWith(sendPending: false));
        // Both retried and optimistic new rows are already in `outgoing` as
        // `sending`: deliver directly.
        await _deliver(key, text);
      case SendOutcomeKind.refused:
        final error = outcome.error;
        if (retried != null && error is CannotMessageException) {
          // Nothing to retry: the row goes, as in a failed plain send.
          _outbox.forgetKey(_scope, text);
        }
        emit(
          state.copyWith(
            sendPending: false,
            draft: retried == null && state.draft.text.isEmpty
                ? _analyze(text)
                : null,
            outgoing: retried == null
                ? _replace(key, null)
                : _replace(
                    key,
                    error is CannotMessageException ? null : retried,
                  ),
            replyToMessageId: replyBack(),
            refusedProblem: outcome.problem,
            refusedVaultBlocked:
                outcome.problem == SendProblem.blocked &&
                (_vaultNotOpen?.call() ?? false),
            error: error,
            degraded: error is DegradedModeException,
            cannotMessage: error is CannotMessageException ? true : null,
          ),
        );
        if (error is CannotMessageException) onCannotMessage?.call();
    }
  }

  /// Whether a photo can be sent now (messaging phase 3.7): only through the
  /// encrypted port, to a conversation that has an id and is encrypted, one
  /// send at a time.
  bool get canSendPhoto =>
      _encrypted != null &&
      _conversationId != null &&
      (_encryptedChat?.call() ?? false) &&
      !state.isSending &&
      !state.degraded;

  /// Sends the uploaded image [media], with the field's text as its caption
  /// when that text can be sent. The port saves the row; the thread shows it.
  /// Never in plaintext: a conversation that turns out not to be encrypted
  /// sends nothing and says so.
  Future<void> sendPhoto(pb.MessageMedia media) async {
    final port = _encrypted;
    final id = _conversationId;
    if (port == null || id == null || state.isSending) return;
    final caption = state.draft.canPost ? photoCaptionOf(state.draft.text) : '';
    final replyTo = _replyNow();
    emit(state.copyWith(sendPending: true, clearError: true));
    onActivity?.call();
    final SendOutcome outcome;
    try {
      outcome = await port.send(
        to: ThreadRef.conversation(id),
        localId: _uuid.v4(),
        text: caption,
        media: media,
        replyToMessageId: replyTo,
      );
    } on Object catch (_, stack) {
      // Never the thrown object: an ArgumentError can carry what was typed.
      onUnexpectedError?.call(StateError('sendPhoto'), stack);
      if (!isClosed) {
        emit(
          state.copyWith(
            sendPending: false,
            error: const UnknownApiException('Something went wrong.'),
          ),
        );
      }
      return;
    }
    if (isClosed) return;
    switch (outcome.kind) {
      case SendOutcomeKind.queued:
        emit(
          state.copyWith(
            sendPending: false,
            draft: caption.isNotEmpty && state.draft.text == caption
                ? analyzePostDraft('')
                : null,
            replyToMessageId: state.replyToMessageId == replyTo ? '' : null,
          ),
        );
        onActivity?.call();
      case SendOutcomeKind.notEncrypted:
        emit(
          state.copyWith(
            sendPending: false,
            error: const ValidationException(
              kPhotosEncryptedOnly,
              field: kComposerOwnRefusal,
            ),
          ),
        );
      case SendOutcomeKind.refused:
        final error = outcome.error;
        emit(
          state.copyWith(
            sendPending: false,
            refusedProblem: outcome.problem,
            refusedVaultBlocked:
                outcome.problem == SendProblem.blocked &&
                (_vaultNotOpen?.call() ?? false),
            error: error,
            degraded: error is DegradedModeException,
            cannotMessage: error is CannotMessageException ? true : null,
          ),
        );
        if (error is CannotMessageException) onCannotMessage?.call();
    }
  }

  /// The screen is gone before a retried row's answer was used: the row waits
  /// in the outbox as "Not sent" again.
  void _keepFailed(
    String key,
    OutgoingMessage? retried, {
    AppException? error,
  }) {
    if (retried == null) return;
    _outbox.markFailed(
      _scope,
      key,
      error ??
          retried.error ??
          const UnknownApiException('Something went wrong.'),
    );
  }

  /// Draft mode: the conversation of the first send is known (from the
  /// port's answer or from its thread). Once only; later calls do nothing.
  void conversationKnown(String conversationId) {
    final recipient = recipientUserId;
    if (isClosed ||
        _conversationId != null ||
        recipient == null ||
        conversationId.isEmpty) {
      return;
    }
    _outbox.drop(MessageOutbox.draftScope(recipient));
    _conversationId = conversationId;
    onConversationCreated?.call(conversationId);
  }

  /// The "Not sent. Tap to retry" row: resends it with the key it was first
  /// sent with. An explicit tap also lifts the degraded hold.
  Future<void> retry(String localId) async {
    final port = _encrypted;
    if (port != null && !state.outgoing.any((m) => m.localId == localId)) {
      // A row of the port's thread (the port owns its retry).
      try {
        await port.retrySend(localId);
      } on Object catch (_, stack) {
        onUnexpectedError?.call(StateError('retrySend'), stack);
      }
      return;
    }
    if (state.isSending) return;
    final index = state.outgoing.indexWhere((m) => m.localId == localId);
    if (index < 0 || state.outgoing[index].status != OutgoingStatus.failed) {
      return;
    }
    final entry = state.outgoing[index];
    if (port != null) {
      // The pipeline decides again (the vault may have stopped being ready, or
      // the conversation become encrypted): never plaintext around the port.
      // A not-encrypted or refused answer saved nothing, so the id is free.
      emit(state.copyWith(degraded: false, clearError: true));
      await _sendThroughPort(
        port,
        entry.localId,
        entry.text,
        replyTo: entry.replyToMessageId,
        retried: entry,
      );
      return;
    }
    // No port: today's plaintext retry, never under `e2ee_required`.
    if (_plaintextRefused(entry.localId, retried: entry)) return;
    emit(
      state.copyWith(
        outgoing: _replace(
          localId,
          entry.copyWith(status: OutgoingStatus.sending, clearError: true),
        ),
        degraded: false,
        clearError: true,
      ),
    );
    onActivity?.call();
    await _deliver(entry.localId, entry.text);
  }

  /// The "Discard" action of an own row that is not delivered (gate items 14
  /// and 15): the port's answer, which the screen shows with
  /// `unsentDiscardText`. Null with no port. The port never throws; a throw
  /// anyway is reported as a fixed step and answers `notDecided` (nothing
  /// changed, try again), never `discarded`: an unknown outcome is not a
  /// deletion.
  Future<UnsentDiscard?> discardUnsent(String localId) async {
    final port = _encrypted;
    if (port == null) return null;
    try {
      return await port.discardUnsent(localId);
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('discardUnsent'), stack);
      return UnsentDiscard.notDecided;
    }
  }

  /// Deletes one unreadable unsent row of this conversation. [handle] is one
  /// of the thread's `unreadableUnsent` and is passed back unchanged; it is
  /// never shown, logged or routed. False with no port, no conversation yet,
  /// a refusal, or a throw (reported as a fixed step).
  Future<bool> deleteUnreadableUnsent(String handle) async {
    final port = _encrypted;
    final id = _conversationId;
    if (port == null || id == null) return false;
    try {
      return await port.deleteUnreadableUnsent(id, handle);
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('deleteUnreadableUnsent'), stack);
      return false;
    }
  }

  List<OutgoingMessage> _replace(String localId, OutgoingMessage? next) => [
    for (final m in state.outgoing)
      if (m.localId != localId) m else ?next,
  ];

  /// Plan 6 Task 1.B: whether `e2ee_required` refuses a plaintext send of
  /// the row [key] now. When it does, the composer shows the refusal
  /// ([_requiredProblem]: no send at all, neither plaintext nor encrypted)
  /// and nothing is sent; [retried], or a row of [key] that was already
  /// sending, is kept as a failed row in its place. Asked at every entry to a
  /// plaintext send and once more right before the call ([_deliver]).
  bool _plaintextRefused(String key, {OutgoingMessage? retried}) {
    if (!_encryptionRequired()) return false;
    _refuseUnderRequired(key, retried);
    return true;
  }

  /// The refusal of a plaintext send under `e2ee_required`: with no port
  /// this device cannot hold a vault (security L5), otherwise this device may
  /// not start encryption.
  SendProblem get _requiredProblem => _encrypted == null
      ? SendProblem.requiredNotOnThisDevice
      : SendProblem.requiredUnavailable;

  void _refuseUnderRequired(String key, OutgoingMessage? retried) {
    if (isClosed) {
      // The screen is gone: a row of [key] waits in the outbox as "Not sent".
      final row =
          retried ?? state.outgoing.where((m) => m.localId == key).firstOrNull;
      _keepFailed(key, row);
      return;
    }
    OutgoingMessage? row = retried;
    if (row == null) {
      for (final m in state.outgoing) {
        if (m.localId == key && m.status == OutgoingStatus.sending) {
          row = m.copyWith(status: OutgoingStatus.failed);
        }
      }
    }
    emit(
      state.copyWith(
        sendPending: false,
        outgoing: row == null ? null : _replace(key, row),
        refusedProblem: _requiredProblem,
        clearError: true,
      ),
    );
  }

  Future<void> _deliver(String key, String text) async {
    // The last check before the one plaintext call of this composer (the
    // plaintext-send guard pins it here).
    if (_plaintextRefused(key)) return;
    final pb.SendMessageResponse response;
    try {
      final id = _conversationId;
      response = await _repository.sendMessage(
        idempotencyKey: key,
        text: text,
        conversationId: id,
        recipientUserId: id == null ? recipientUserId : null,
      );
    } on AppException catch (error, stack) {
      if (error is UnknownApiException) onUnexpectedError?.call(error, stack);
      _fail(key, text, error);
      return;
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('sendMessage'), stack);
      _fail(key, text, const UnknownApiException('Something went wrong.'));
      return;
    }
    _outbox.forgetKey(_scope, text);
    if (isClosed) {
      // The screen is gone but the server has the message: drop its row.
      _outbox.removeRow(_scope, key);
      return;
    }
    emit(
      state.copyWith(
        outgoing: _replace(
          key,
          state.outgoing
              .firstWhere((m) => m.localId == key)
              .copyWith(status: OutgoingStatus.sent, sent: response.message),
        ),
      ),
    );
    if (_conversationId == null) {
      // Draft mode: the server named the conversation. Later sends use it.
      final created =
          response.hasConversation() && response.conversation.id.isNotEmpty
          ? response.conversation.id
          : response.message.conversationId;
      if (created.isNotEmpty) {
        _outbox.drop(MessageOutbox.draftScope(recipientUserId!));
        _conversationId = created;
        onConversationCreated?.call(created);
        if (isClosed) return;
      }
    }
    try {
      await onSent?.call();
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('onSent'), stack);
    }
    if (isClosed) return;
    emit(state.copyWith(outgoing: _replace(key, null)));
  }

  void _fail(String key, String text, AppException error) {
    if (isClosed) {
      // The screen is gone: a failed row waits in the outbox for a retry.
      if (error is CannotMessageException) {
        _outbox
          ..forgetKey(_scope, text)
          ..removeRow(_scope, key);
      } else {
        _outbox.markFailed(_scope, key, error);
      }
      return;
    }
    if (error is CannotMessageException) {
      // Nothing to retry: the row goes and the thread turns read-only.
      _outbox.forgetKey(_scope, text);
      emit(
        state.copyWith(
          outgoing: _replace(key, null),
          cannotMessage: true,
          clearError: true,
        ),
      );
      onCannotMessage?.call();
      return;
    }
    emit(
      state.copyWith(
        outgoing: _replace(
          key,
          state.outgoing
              .firstWhere((m) => m.localId == key)
              .copyWith(status: OutgoingStatus.failed, error: error),
        ),
        error: error,
        degraded: error is DegradedModeException,
      ),
    );
  }
}
