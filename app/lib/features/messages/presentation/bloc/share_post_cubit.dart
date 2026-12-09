import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart'
    show ConversationEncryption;
import '../../data/messaging_repository.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../domain/messaging_feature_flag.dart';
import '../e2ee/encryption_error_messages.dart';
import '../share_post_error_messages.dart';

/// Where one recipient of a share stands.
enum ShareRowStatus {
  /// Chosen, nothing sent yet.
  idle,

  /// The send to this person is in flight.
  sending,

  /// Sent (also a replay of an earlier send with the same key).
  sent,

  /// The server refused this send; see [ShareRecipient.error].
  failed,

  /// Not tried because an earlier answer ended the whole share.
  skipped,
}

/// One chosen person and the outcome of the send to them.
@immutable
class ShareRecipient {
  const ShareRecipient({
    required this.peer,
    required this.key,
    this.status = ShareRowStatus.idle,
    this.error,
    this.problem = SendProblem.none,
  });

  final common.AuthorSnapshot peer;

  /// This person's idempotency key, made once for the share action and reused
  /// when the row is retried (a retry returns the stored message).
  final String key;
  final ShareRowStatus status;
  final AppException? error;

  /// The port's reason when it refused this send with no typed [error]
  /// (the text drawn is then `composerRefusalText(problem, null)`).
  final SendProblem problem;

  ShareRecipient withStatus(
    ShareRowStatus status, {
    AppException? error,
    SendProblem problem = SendProblem.none,
  }) => ShareRecipient(
    peer: peer,
    key: key,
    status: status,
    error: error,
    problem: problem,
  );
}

@immutable
class SharePostState {
  const SharePostState({
    this.recipients = const [],
    this.caption = '',
    this.limitHit = false,
    this.started = false,
    this.endedBy,
  });

  /// In the order they were chosen, which is the order they are sent.
  final List<ShareRecipient> recipients;
  final String caption;

  /// The user tried a sixth person; shown as a hint until the next change.
  final bool limitHit;

  /// Send was pressed: the rows are locked and show their results.
  final bool started;

  /// The error that ended the whole share (the rest are "Not sent"), or null.
  final AppException? endedBy;

  bool get sending => recipients.any((r) => r.status == ShareRowStatus.sending);

  /// Rows a (re)send would try.
  int get pending => recipients
      .where(
        (r) =>
            r.status == ShareRowStatus.idle ||
            r.status == ShareRowStatus.failed ||
            r.status == ShareRowStatus.skipped,
      )
      .length;

  bool get allSent =>
      recipients.isNotEmpty &&
      recipients.every((r) => r.status == ShareRowStatus.sent);

  bool get canSend => recipients.isNotEmpty && !sending && pending > 0;

  bool isSelected(String userId) =>
      recipients.any((r) => r.peer.userId == userId);

  /// The error to show once under the rows: the one that ended the share, else
  /// the newest failed row's.
  AppException? get lastError {
    if (endedBy != null) return endedBy;
    for (final r in recipients.reversed) {
      if (r.status == ShareRowStatus.failed) return r.error;
    }
    return null;
  }

  /// The port's refusal reason of the row [lastError] comes from (none when
  /// the share ended or the error is typed).
  SendProblem get lastProblem {
    if (endedBy != null) return SendProblem.none;
    for (final r in recipients.reversed) {
      if (r.status == ShareRowStatus.failed) return r.problem;
    }
    return SendProblem.none;
  }

  SharePostState copyWith({
    List<ShareRecipient>? recipients,
    String? caption,
    bool? started,
    bool limitHit = false,
    Object? endedBy = _keep,
  }) => SharePostState(
    recipients: recipients ?? this.recipients,
    caption: caption ?? this.caption,
    limitHit: limitHit,
    started: started ?? this.started,
    endedBy: identical(endedBy, _keep)
        ? this.endedBy
        : endedBy as AppException?,
  );
}

const Object _keep = Object();

/// How one row routes when the share is unchecked (see `_routeOf`).
enum _Route { plain, encrypted, unknown }

/// One answer of the share check: the id to share, or the refusal. A class,
/// not a record: nothing here may print the post id.
class _ShareCheck {
  const _ShareCheck.passed(String this.sharedPostId) : refusal = null;
  const _ShareCheck.refused(AppException this.refusal) : sharedPostId = null;

  final String? sharedPostId;
  final AppException? refusal;
}

/// The server's share check (`MessagingRepository.checkPostShare`): the id to
/// share, or a typed refusal.
typedef SharePostCheck = Future<String> Function(String postId);

/// Sends one post to up to [kSharePostMaxRecipients] people, one
/// `SendMessage` after another (never in parallel: the per-minute bucket and
/// a result list in order), each with its own idempotency key and its own
/// result row.
///
/// - The server decides everything (blocks, DM policy, requests, caps, the
///   post's visibility); a refusal of one recipient does not stop the rest.
///   An answer that would be the same for everyone (the post is gone or
///   protected, the flag, a rate limit, read-only, no connection) ends the
///   share: the rows after it are marked "Not sent" and can be retried.
/// - The caller's own account cannot be chosen.
/// - [isEnabled] is checked before every send, so a flag that turned off
///   while the picker was open sends nothing.
/// - Nothing here logs or reports the caption.
class SharePostCubit extends Cubit<SharePostState> {
  SharePostCubit({
    required MessagingRepository repository,
    required this.postId,
    required this.url,
    this.ownUserId,
    bool Function()? isEnabled,
    EncryptedMessaging? encrypted,
    SharePostCheck? check,
    bool Function()? checkEnabled,
    bool Function()? mayStartEncryption,
    bool Function()? vaultNotReady,
    required bool Function() encryptionRequired,
    this.onUnexpectedError,
    Uuid? uuid,
  }) : _repository = repository,
       _encryptionRequired = encryptionRequired,
       _encrypted = encrypted,
       _check = check,
       _checkEnabled = checkEnabled ?? (() => false),
       _mayStart = mayStartEncryption ?? (() => true),
       _vaultNotReady = vaultNotReady ?? (() => false),
       _isEnabled = isEnabled ?? (() => true),
       _uuid = uuid ?? const Uuid(),
       super(const SharePostState());

  final MessagingRepository _repository;

  /// The encrypted port, tried first for each person; null: today's path.
  final EncryptedMessaging? _encrypted;

  /// The server's share check, asked once before an encrypted share (the
  /// server cannot see the post id inside the ciphertext); see [_checkShare].
  final SharePostCheck? _check;

  /// Whether `dm_share_check` is in the user's enabled features (and only
  /// that: `e2ee_dm` is not a term). While it is on, ONE `CheckPostShare`
  /// runs, then every row goes through the port as before. While it is off
  /// (see [_routeOf]) a row known to be plain is sent as today's plain share
  /// (the server sees `sharedPostId` and runs its own check), and a row that
  /// is encrypted, or whose route cannot be known without a lookup, is
  /// refused with the flag-off line and makes no call.
  final bool Function() _checkEnabled;

  /// Whether this device may START encryption now (`e2ee_dm` on). Decides a
  /// recipient with no cached conversation while the check is off: nothing
  /// can start with it off (plain), but with it on the port might start an
  /// encrypted conversation, which an unchecked share must never reach.
  /// Absent means "may start" (fails closed).
  final bool Function() _mayStart;

  /// A vault is known on this device but is not ready: nothing can be
  /// classified, so no row is plain (its route is unknown).
  final bool Function() _vaultNotReady;

  /// Plan 6 Task 1.B: whether a plaintext send must be refused under
  /// `e2ee_required`, read live before each row. Required, so no construction
  /// can forget it; production passes `e2eeRequiredOf` (fails closed while
  /// the flag set is not known). While it answers true no row is sent in
  /// plaintext, whatever routed it there (no port, an unchecked plain row, a
  /// `notEncrypted` answer).
  final bool Function() _encryptionRequired;
  bool _checking = false;
  final bool Function() _isEnabled;
  final Uuid _uuid;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  /// The post to send: the original's id for a REPOST row.
  final String postId;

  /// The canonical link, sent as the text when there is no caption.
  final String url;
  final String? ownUserId;

  /// Chooses or drops [peer]. Ignored for the caller themself and once Send
  /// was pressed; a sixth person only raises [SharePostState.limitHit].
  void toggle(common.AuthorSnapshot peer) {
    if (isClosed || state.started) return;
    if (peer.userId.isEmpty || peer.userId == ownUserId) return;
    final rows = state.recipients;
    if (state.isSelected(peer.userId)) {
      emit(
        state.copyWith(
          recipients: [
            for (final r in rows)
              if (r.peer.userId != peer.userId) r,
          ],
        ),
      );
      return;
    }
    if (rows.length >= kSharePostMaxRecipients) {
      emit(state.copyWith(limitHit: true));
      return;
    }
    emit(
      state.copyWith(
        recipients: [
          ...rows,
          ShareRecipient(peer: peer, key: _uuid.v4()),
        ],
      ),
    );
  }

  void setCaption(String value) {
    if (isClosed || state.started || value == state.caption) return;
    emit(state.copyWith(caption: value));
  }

  /// The text of every send: the caption (one paragraph) or, with none, the
  /// post link, so a client that predates the card still shows a link.
  String get text {
    final caption = state.caption.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    if (caption.isEmpty) return url;
    // A link-only share has no card to carry the link: it stays in the text.
    return postId.isEmpty ? '$caption $url' : caption;
  }

  /// Sends to every row that is not sent yet, in order. Pressed again after a
  /// failure it retries the failed and the skipped rows with their own keys.
  Future<void> send() async {
    if (isClosed || _checking || !state.canSend) return;
    final body = text;
    final ids = [
      for (final r in state.recipients)
        if (r.status != ShareRowStatus.sent) r.peer.userId,
    ];
    // With no port (or no post) the flag is read only in the loop, as before.
    final guarded = _encrypted != null && postId.isNotEmpty;
    // With a port the share is CHECKED (one `CheckPostShare`, then the port
    // sends) when `dm_share_check` is on and there is a check function. The
    // flag being off for the whole share is decided here only when the share
    // itself is off; otherwise the rows are routed one by one below.
    if (guarded && !_isEnabled()) {
      emit(state.copyWith(started: true, endedBy: null));
      _endShare(
        ids,
        const FeatureDisabledException(
          'This feature is not available.',
          feature: kFeatureDmPostShare,
        ),
      );
      return;
    }
    final checking = guarded && _check != null && _checkEnabled();
    // Check off: no row reaches the port's `send` (an unchecked share must
    // never reach an encrypted conversation); [_routeOf] decides per row.
    final unchecked = guarded && !checking;
    // The post the port shares: the id the check returned (a REPOST's
    // original), else the post's own.
    var sharedId = postId;
    if (checking) {
      // One emit, so an earlier failure is never shown again: the first row
      // goes to the existing sending state, the others are cleared to idle.
      emit(
        state.copyWith(
          started: true,
          endedBy: null,
          recipients: [
            for (final r in state.recipients)
              if (r.peer.userId == ids.first)
                r.withStatus(ShareRowStatus.sending)
              else if (ids.contains(r.peer.userId))
                r.withStatus(ShareRowStatus.idle)
              else
                r,
          ],
        ),
      );
      // The server cannot see the post inside the ciphertext, so it is asked
      // once through CheckPostShare, in the existing sending state, before
      // any send.
      _checking = true;
      _ShareCheck result;
      try {
        result = await _checkShare();
      } finally {
        _checking = false;
      }
      if (isClosed) return;
      final refusal = result.refusal;
      if (refusal != null) {
        for (final id in ids) {
          _setRow(id, ShareRowStatus.failed, error: refusal);
        }
        return;
      }
      sharedId = result.sharedPostId!;
    } else {
      emit(state.copyWith(started: true, endedBy: null));
    }
    for (var i = 0; i < ids.length; i++) {
      if (isClosed) return;
      final id = ids[i];
      if (!_isEnabled()) {
        _endShare(
          ids.sublist(i),
          FeatureDisabledException(
            'This feature is not available.',
            feature: postId.isEmpty ? kFeatureMessaging : kFeatureDmPostShare,
          ),
        );
        return;
      }
      _setRow(id, ShareRowStatus.sending);
      try {
        final row = _row(id);
        final port = _encrypted;
        if (unchecked) {
          // Check off: a row known to be plain goes as today's plain share
          // below; an encrypted row, or one whose route cannot be known
          // without a lookup, is refused with no call.
          if (await _routeOf(port!, row) != _Route.plain) {
            _setRow(
              id,
              ShareRowStatus.failed,
              error: const FeatureDisabledException(
                'This feature is not available.',
                feature: kFeatureDmPostShare,
              ),
            );
            continue;
          }
        }
        // With a port the person is addressed only from the snapshot the
        // row was chosen from (R1). The port is tried first.
        SendOutcome? outcome;
        if (port != null && !unchecked) {
          try {
            outcome = await port.send(
              to: ThreadRef.recipientOf(row.peer),
              localId: row.key,
              text: body,
              sharedPostId: sharedId,
            );
          } on Object catch (_, stack) {
            // Never the thrown object: it may carry the caption.
            onUnexpectedError?.call(StateError('send'), stack);
            _setRow(
              id,
              ShareRowStatus.failed,
              error: const UnknownApiException('Something went wrong.'),
            );
            continue;
          }
        }
        switch (outcome?.kind) {
          case SendOutcomeKind.queued:
            _setRow(id, ShareRowStatus.sent);
            continue;
          case SendOutcomeKind.refused:
            final error =
                outcome!.error ??
                UnknownApiException(
                  composerRefusalParagraph(outcome.problem, null),
                );
            _setRow(
              id,
              ShareRowStatus.failed,
              error: error,
              problem: outcome.error == null
                  ? outcome.problem
                  : SendProblem.none,
            );
            if (sharePostErrorEndsShare(error)) {
              _endShare(ids.sublist(i + 1), error);
              return;
            }
            continue;
          case SendOutcomeKind.notEncrypted || null:
            break;
        }
        // Plan 6 Task 1.B: every route to the plaintext call (no port, an
        // unchecked plain row, a notEncrypted answer) stops here under
        // `e2ee_required` (the plaintext-send guard pins this check).
        if (_plaintextRefused(id)) continue;
        await _repository.sendMessage(
          idempotencyKey: row.key,
          text: body,
          recipientUserId: id,
          // A link-only share (a plan) names no post.
          sharedPostId: postId.isEmpty ? null : postId,
        );
        _setRow(id, ShareRowStatus.sent);
      } on AppException catch (error) {
        _setRow(id, ShareRowStatus.failed, error: error);
        if (sharePostErrorEndsShare(error)) {
          _endShare(ids.sublist(i + 1), error);
          return;
        }
      } catch (_, stack) {
        onUnexpectedError?.call(StateError('sendShare'), stack);
        _setRow(
          id,
          ShareRowStatus.failed,
          error: const UnknownApiException('Something went wrong.'),
        );
      }
    }
  }

  /// The server's share check, asked ONCE for the whole share action: the id
  /// to put in the message (the original's for a REPOST), or the error that
  /// refuses the share for every recipient. The server applies SendMessage's
  /// rules, so an [AppException] is returned as is (the copy is the send's).
  /// Fails closed: anything unexpected refuses as
  /// [ProtectedAccountException]. Nothing about the
  /// post is logged or reported (a fixed StateError at most).
  Future<_ShareCheck> _checkShare() async {
    // [send] already refused a share with no check function or the flag off.
    final check = _check;
    if (check == null) {
      return const _ShareCheck.refused(ProtectedAccountException());
    }
    try {
      final sharedId = await check(postId);
      if (sharedId.isEmpty) throw StateError('sharedPost');
      return _ShareCheck.passed(sharedId);
    } on AppException catch (error) {
      return _ShareCheck.refused(error);
    } on Object catch (_, stack) {
      try {
        onUnexpectedError?.call(StateError('sharedPost'), stack);
      } on Object {
        // A failing reporter must not leave the rows stuck in "sending".
      }
      return const _ShareCheck.refused(ProtectedAccountException());
    }
  }

  /// How a row routes WITHOUT sending, from what exists already: the cached
  /// conversation with the person, the cache's sticky encrypted marker, the
  /// vault's known set (`hasLocal`) and the header. No RPC, no vault read
  /// beyond `hasLocal`, nothing saved. A recipient with no cached conversation
  /// is plain only while nothing may START encryption (`e2ee_dm` off);
  /// otherwise its route is unknowable without the port's device lookup and
  /// the share is refused. Anything unexpected is not plain (fails closed).
  Future<_Route> _routeOf(EncryptedMessaging port, ShareRecipient row) async {
    try {
      if (_vaultNotReady()) return _Route.unknown;
      final conversation = await _repository.cachedConversationWith(
        row.peer.userId,
      );
      if (conversation == null || conversation.id.isEmpty) {
        return _mayStart() ? _Route.unknown : _Route.plain;
      }
      if (conversation.encryption ==
              ConversationEncryption.CONVERSATION_ENCRYPTION_MLS ||
          port.hasLocal(conversation.id) ||
          await _repository.cachedEverEncrypted(conversation.id)) {
        return _Route.encrypted;
      }
      return _Route.plain;
    } on Object catch (_, stack) {
      try {
        onUnexpectedError?.call(StateError('shareRoute'), stack);
      } on Object {
        // A failing reporter must not leave the row stuck in "sending".
      }
      return _Route.unknown;
    }
  }

  /// Plan 6 Task 1.B: whether `e2ee_required` refuses the plaintext send to
  /// [userId] now. When it does the row fails (nothing is sent, neither
  /// plaintext nor encrypted) and the share goes on to the next person.
  bool _plaintextRefused(String userId) {
    if (!_encryptionRequired()) return false;
    _refuseUnderRequired(userId);
    return true;
  }

  /// The failed row of a plaintext send refused under `e2ee_required`: with
  /// no port this device cannot hold a vault (security L5,
  /// [SendProblem.requiredNotOnThisDevice]); otherwise this device may not
  /// start encryption ([SendProblem.requiredUnavailable]).
  void _refuseUnderRequired(String userId) {
    final problem = _encrypted == null
        ? SendProblem.requiredNotOnThisDevice
        : SendProblem.requiredUnavailable;
    _setRow(
      userId,
      ShareRowStatus.failed,
      error: UnknownApiException(composerRefusalParagraph(problem, null)),
      problem: problem,
    );
  }

  ShareRecipient _row(String userId) =>
      state.recipients.firstWhere((r) => r.peer.userId == userId);

  void _setRow(
    String userId,
    ShareRowStatus status, {
    AppException? error,
    SendProblem problem = SendProblem.none,
  }) {
    if (isClosed) return;
    emit(
      state.copyWith(
        recipients: [
          for (final r in state.recipients)
            if (r.peer.userId == userId)
              r.withStatus(status, error: error, problem: problem)
            else
              r,
        ],
      ),
    );
  }

  /// [error] ended the share: every row of [userIds] that is not sent is
  /// "Not sent" (a failed one keeps its own error).
  void _endShare(List<String> userIds, AppException error) {
    if (isClosed) return;
    emit(
      state.copyWith(
        recipients: [
          for (final r in state.recipients)
            if (userIds.contains(r.peer.userId) &&
                r.status != ShareRowStatus.sent &&
                r.status != ShareRowStatus.failed)
              r.withStatus(ShareRowStatus.skipped)
            else
              r,
        ],
        endedBy: error,
      ),
    );
  }
}
