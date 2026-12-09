import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../../../core/crypto/mls_pair.dart';
import '../../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';

/// Memory-only facts per conversation, reset at sign-out and on a new vault.
/// Nothing here is persisted: after a restart every field starts again, which
/// only ever delays a decision (a removal, a send), never advances it. No
/// `toString` (it holds a user reference and device ids).
class ConversationContext {
  /// The reference exactly as the client holds it; never logged.
  String? peerUserId;

  /// Null: not known yet (treated as an unaccepted incoming request). Set
  /// only from a `ListMessages` header or an inbox row, never from a send
  /// answer (Task 7 audit L5, Task 9 brief amendment 2).
  bool? incomingRequest;

  /// A `ListMessages` header or an inbox row of this run put the
  /// conversation in this user's Requests folder (an incoming request not
  /// accepted yet). Task 9's `acceptForReply` calls `AcceptMessageRequest`
  /// only while this holds; a send answer never sets it.
  bool requestSeenInHeader = false;

  /// Task 9 brief amendment 1: the acceptance steps ran in this run, or
  /// the vault already said accepted, after a header's ACCEPTED was seen.
  /// While false, every header or inbox row saying ACCEPTED hands the
  /// conversation to [ConversationContexts.onAcceptedSeen].
  bool acceptanceSettled = false;

  /// A header's ACCEPTED was seen while this vault kept neither a sync
  /// record nor a group for the conversation, so the acceptance steps did
  /// not run (a since-poll later carries no header, so the sight would be
  /// lost). The next catch-up pass that finds a record or a group hands the
  /// conversation to [ConversationContexts.onAcceptedSeen] again. Memory
  /// only, one bool per conversation (cleared with the contexts); never
  /// set from a decrypted message.
  bool acceptedSightingHeld = false;

  /// A full sight (a server row, [ConversationContexts.note] without
  /// `peerOnly`) of this conversation was taken in this run.
  bool fullSightSeen = false;

  /// The thread's refresh was already asked to be a first-page read in this
  /// run (`E2eePipeline.wantsFirstPage` answers true once per run).
  bool firstPageAsked = false;

  /// The thread cannot be answered (the server said CANNOT_MESSAGE, a block
  /// or the like): [canReply] is false, and a held acceptance sighting is
  /// forgotten (the conversation is not one to settle).
  void noteCannotMessage() {
    canReply = false;
    canReplyLoweredByList = false;
    acceptedSightingHeld = false;
  }

  /// [canReply] is false because a LIST row said so (only a list row undoes
  /// that); a header's or a refusal's false is not this.
  bool canReplyLoweredByList = false;

  /// A list row said true while a header's or a refusal's false stands: the
  /// thread's next refresh is asked to read one more first page. Used at most
  /// once per conversation and run ([extraFirstPageUsed]).
  bool extraFirstPageOwed = false;
  bool extraFirstPageUsed = false;

  /// A catch-up pass or a state build ([ConversationCrypto.describeState]) of
  /// this run has read the stored record, so [acceptanceSettled] is known.
  bool stateKnown = false;

  /// Whether the thread can be answered: from a `ListMessages` header or an
  /// inbox row of this run (never a send answer or a cached row, audit
  /// L6), or false after a CANNOT_MESSAGE answer.
  bool canReply = true;

  /// The removal clock: when this run first knew the conversation accepted.
  DateTime? acceptedSeenAt;

  /// R7: commits applied to the server's current pair AND attribution complete
  /// AND (security read M10) one `pullLive` of the current pair completed since
  /// the last start.
  bool syncedSinceStart = false;

  /// M10: the pair of the last completed `pullLive` this run; null at start.
  MlsPair? livePulledAt;

  /// M4: first deferred list met while a member is unattributed.
  DateTime? deferredSince;

  /// A new member has not been attributed with usable lists yet.
  bool attributionPending = false;

  /// M2: the last attribution or reconciliation met an unreadable list.
  bool listUnverifiable = false;

  /// Device id hex -> time first seen unattributed.
  final Map<String, DateTime> firstSeenUnattributed = {};

  /// Device id hex -> `fetchedAt` of the first counting miss.
  final Map<String, DateTime> firstMiss = {};
  bool clearedAtReadThisRun = false;

  /// A remembered stuck answer of the last catch-up (memory only: a restart
  /// finds out again at the next catch-up).
  bool stuck = false;

  /// Device id hexes met unknown in this run (for `unknownDevicePresent`).
  final Set<String> unknownDevices = {};

  /// Device id hex -> pair at which an `unknownDevice` row was written this
  /// run (once per device and pair).
  final Set<String> unknownRowsWritten = {};

  /// A member was concluded (attributed or flagged) in this run for the
  /// current pair, so [attributeMembers] need not run again.
  bool attributionConcluded = false;

  /// The time of the one scheduled re-attribution, when a peer fetch did not
  /// count yet.
  DateTime? reattributeAt;

  /// The server's current pair as the last catch-up pass of this run read
  /// it; null before one (`describeState`'s "server's last known
  /// generation").
  MlsPair? serverPair;

  /// Audit M1: [serverPair] is the answer the LAST catch-up of this run got.
  /// Cleared when a catch-up starts and set only where [serverPair] is
  /// assigned from a commit listing's answer, so a catch-up interrupted
  /// before its listing answered leaves it false (with [serverPair] at an
  /// older answer). [syncedSinceStart] is set true only while this holds: a
  /// completed live pull never sets it from a stale pair.
  bool serverPairFresh = false;

  // --- the receiver's walks (design rev 3 §2-§5; memory only) -------------

  /// The receive pass running now (single flight): a second `pullLive`
  /// joins it. The receiver types it; null when none runs.
  Future<Object?>? running;

  /// Bumped by every write of the receive record (a reconcile page's too),
  /// and also with NO record write: when a tombstone page notes a tombstone
  /// not noted before in this run (an epoch page in flight may still hold
  /// that message as readable), and by an arming, a retirement or a walk
  /// restart whose write body found nothing to write. A page listed without
  /// the lock is
  /// applied only when it is unchanged, and the pass's "listed to the end"
  /// fact ([listedToEndIn]) is forgotten when it changes.
  int serial = 0;

  /// The since token of the last probe page that was not processed, with
  /// the stored token it was asked with and when it was fetched (the
  /// receiver's call sequence). Saved by §4 rule 2 only.
  ({String token, String sentWith, int seq})? endToken;

  /// The sequence number of the open walk's last listing start this run.
  int? openListingSeq;

  /// The sink refused or left a close (or orphan) walk unfinished, so a
  /// catch-up ended `interrupted` with a commit waiting at this pair (the
  /// highest group pair any such signal saw; the sink's own pair when the
  /// group's was not known): once no walk of the current or a later pair is
  /// left, the end of a pass runs one catch-up. Cleared when one answers
  /// other than `interrupted`, or once the group's current pair is strictly
  /// past it (the fast path or another catch-up applied the commit). Not
  /// cleared when an older walk ends (the commit that waited for it is
  /// still unapplied). Null: none due.
  MlsPair? catchUpDueAt;

  /// The highest pair above the group's that an unprocessed probe page held
  /// (its since token may be saved past it): the end of a pass runs one
  /// catch-up while the current pair is below it, until one answers other
  /// than `interrupted`. Null: none.
  MlsPair? laterPairSeen;

  /// The group pair at which the end-of-pass catch-up last applied nothing
  /// and left no walk: a second such run at the same pair waits twice as
  /// long, doubling up to the walk backoff's cap. Reset (with the two
  /// fields below) when the pair moves, or a catch-up there applies
  /// something or leaves a walk; never by a pass that returns `complete`.
  /// Null: no streak.
  MlsPair? fruitlessCatchUpAt;

  /// The end-of-pass catch-up's own wait (never the walks'): no end-of-pass
  /// catch-up before [catchUpNotBefore]; [catchUpBackoff] is the last wait
  /// of the streak. The walks and the sink are not held by it.
  DateTime? catchUpNotBefore;
  Duration? catchUpBackoff;

  /// The walk backoff after an order violation, a missing order echo, an
  /// RPC failure or the restart cap: no walk before [walkBackoffUntil];
  /// [walkBackoff] doubles from 1 min to 1 h, reset by an applied page.
  DateTime? walkBackoffUntil;
  Duration? walkBackoff;

  /// Refused page tokens this run (at most 2 restarts, §3.2).
  int walkRestarts = 0;

  /// Counters of this run: pages without the order echo, pages out of
  /// order, and pages listed without the lock that were discarded.
  int orderMissing = 0;
  int orderViolation = 0;
  int discardedPages = 0;

  // --- the receiver's reconcile walk (design rev 3 §8.2; memory only) -----

  /// No tombstone listing before this time (a refused, failed or
  /// out-of-order listing); [reconcileBackoff] is its last wait, 1 min
  /// doubling to 1 h, reset by an applied page. The failures that bound a
  /// final attempt's wait are counted in the sealed receive record, not
  /// here. The probe and the walks are not held by it.
  DateTime? reconcileNotBefore;
  Duration? reconcileBackoff;

  /// Counters of this run: tombstone pages refused for their shape or
  /// order, and tombstone pages listed without the lock that were
  /// discarded.
  int reconcileViolation = 0;
  int reconcileDiscarded = 0;

  /// The pass whose own reconcile step applied the LAST page of the by-id
  /// tombstone listing after its probe was answered, with [serial] as that
  /// page left it. A fact of that one pass, in memory only and never in
  /// the receive record (a stored mark would have no age: a later reader
  /// could not tell a takedown made since). While it holds, that pass's
  /// final attempts may reach the engine although the reconcile entry
  /// still waits for a since token.
  ({Object pass, int serial})? _listedToEnd;

  /// [pass]'s reconcile step just applied the listing's last page (call
  /// after that page's own change of [serial], with the lock held).
  void noteListedToEnd(Object pass) =>
      _listedToEnd = (pass: pass, serial: serial);

  /// The fact is gone: the pass ended, a since token or an anchor was
  /// retired, the entry was armed, or the listing began again.
  void clearListedToEnd() => _listedToEnd = null;

  /// Whether [pass] itself listed the tombstones to the end and nothing
  /// has written the receive record since ([serial] is unchanged). A
  /// changed [serial] forgets the fact for good; another pass (the sink's,
  /// the public reconcile's) is only answered no.
  bool listedToEndIn(Object pass) {
    final noted = _listedToEnd;
    if (noted == null) return false;
    if (noted.serial != serial) {
      _listedToEnd = null;
      return false;
    }
    return identical(noted.pass, pass);
  }

  /// The pass whose probe was ANSWERED for a request that sent the stored,
  /// non-empty since token, with that token: the pass has seen what changed
  /// since it (a takedown among it). The freshness witness of every engine
  /// call on a DEFERRED message while no reconcile entry stands: a retry,
  /// and a final attempt. A fact of that one pass, in memory only and never
  /// in a sealed record (a stored mark would have no age).
  ///
  /// The token follows that pass's own saves: when the pass itself saves a
  /// since token over exactly this one (the fast path, §4 rule 2: both by
  /// compare-and-set on the token its probe was answered for), the witness
  /// holds for the token it saved ([noteSinceTokenSaved]). Any other stored
  /// token, an empty one above all, is not witnessed.
  ({Object pass, String token})? _probeAnswered;

  /// [pass]'s probe was answered for a request that sent the stored since
  /// token [token] (call with the lock held, after every tombstone of the
  /// answer was noted for the run). An empty token is never a witness.
  void noteProbeAnswered(Object pass, String token) {
    if (token.isNotEmpty) _probeAnswered = (pass: pass, token: token);
  }

  /// [pass] saved the since token [to] over [from] in a transaction that
  /// committed. Only the witnessed pass's own save over the witnessed token
  /// moves the witness; an empty [to] never does.
  void noteSinceTokenSaved(Object pass, String from, String to) {
    final noted = _probeAnswered;
    if (noted == null ||
        to.isEmpty ||
        !identical(noted.pass, pass) ||
        noted.token != from) {
      return;
    }
    _probeAnswered = (pass: pass, token: to);
  }

  /// The witness is gone: the pass ended, or a since token or an anchor was
  /// retired.
  void clearProbeAnswered() => _probeAnswered = null;

  /// Whether [pass] itself holds the witness for [sinceToken], the since
  /// token read fresh in the write body that asks: this running pass's
  /// probe was answered for a request that sent the stored, non-empty since
  /// token, and the stored token is still that one (or the one this pass
  /// saved over it). Another pass (the sink's own, a later one) is only
  /// answered no.
  bool probeAnsweredIn(Object pass, String sinceToken) {
    final noted = _probeAnswered;
    return noted != null &&
        identical(noted.pass, pass) &&
        sinceToken.isNotEmpty &&
        noted.token == sinceToken;
  }

  // --- the receiver's failure rule (design rev 3 §7; memory only) ---------

  /// No engine call of the receiver for THIS conversation before this time:
  /// a group-level failure stopped a pass (1 min, doubling with the group
  /// failure count). Device-level trouble (a device-down answer, the
  /// breaker, an unwitnessed crash) is held receiver-wide, in the receiver.
  /// Cleared when the app resumes.
  DateTime? engineHoldUntil;

  /// Message id -> state (`removed` / `deletedAccount`) of every tombstone
  /// seen this run, oldest first, bounded: a deferred message whose id is
  /// here is never given to the engine again (§7.4 check 2, §8.1).
  final Map<String, String> tombstoned = {};

  /// `generation:epoch` -> the receiver's run id in which that group
  /// reached the group failure maximum: for the rest of that run its
  /// `internal` / `deadline` answers become rows with no probe (§7.2).
  final Map<String, String> groupBroken = {};

  /// `generation:epoch` -> the receiver's run id in which a `process` call
  /// on that group last succeeded: the witness that the group itself works,
  /// without which a full deferred record never evicts (a ruling after the
  /// design, fix round 1).
  final Map<String, String> groupWorked = {};

  /// Message id -> the receiver's count of engine successes when that
  /// message was deferred unwitnessed this run (§7.2): once the count has
  /// grown, the end of a pass promotes it.
  final Map<String, int> unwitnessed = {};

  /// A hint, never a fact a write relies on: the deferred record was read
  /// or written empty by this run's last pass (then a walk does not open
  /// it again for every message). Null: not known.
  bool? deferredEmpty;

  /// A hint: the receive record's group failure count was read or written
  /// null this run (then a process success does not read it again). Null:
  /// not known.
  bool? groupFailuresNull;

  /// How many times the walk backoff was raised this run (every order
  /// violation, missing order echo or restart cap; never an RPC failure).
  /// The receiver reads it around a walk step to tell the walk's own
  /// refusal from a failed or rate-limited call; the refusals that lead to
  /// an abandonment are counted in the sealed receive record, not here.
  int walkBackOffs = 0;
}

/// The [ConversationContext] of every conversation, by id.
class ConversationContexts {
  final Map<String, ConversationContext> _byId = {};

  ConversationContext of(String conversationId) =>
      _byId.putIfAbsent(conversationId, ConversationContext.new);

  /// Whether a context exists for [conversationId] (never creates one).
  @visibleForTesting
  bool has(String conversationId) => _byId.containsKey(conversationId);

  /// Task 9 brief amendment 1 (Task 13 wires it to
  /// `MembershipUpkeep.noteAcceptedSeen`): called, synchronously, with the
  /// conversation id each time a `ListMessages` header or an inbox row says
  /// ACCEPTED while that conversation's [ConversationContext
  /// .acceptanceSettled] is false. It must not wait for anything: the
  /// caller may hold the conversation lock.
  void Function(String conversationId)? onAcceptedSeen;

  /// Plan 5a Task 13 (gate items 45 and 67; the pipeline wires it): called,
  /// synchronously, after every [note] of a `ListMessages` header or an
  /// inbox row read from the server in this run (never a [note] with
  /// `peerOnly`), once its facts are taken. The pipeline hands the row to
  /// the removal queue's `noteConversation` (a parked conversation that
  /// became usable is un-parked, SA M3) and, for `can_reply` true, to
  /// `DeviceDirectory.markUsable`. Like [onAcceptedSeen] it must not wait
  /// for anything: the caller may hold the conversation lock. [note] is
  /// never called inside a `runWrite` body (its callers note a row right
  /// after the RPC that returned it).
  void Function(pb.Conversation row)? onRowNoted;

  /// Takes the facts a conversation header row carries. Never sets
  /// `acceptedSeenAt` (the caller owns the clock).
  ///
  /// [peerOnly]: the row is not a `ListMessages` header or an inbox row
  /// read from the server in THIS run: a `SendMessage` answer, or a cached
  /// row (the drift cache, which `applySent` also fills from send answers,
  /// and which may be a disk row of an earlier run). Only the peer
  /// reference is taken from it: the direction, the state and `can_reply`
  /// it reports are no sight, and never drive the acceptance or a commit
  /// (Task 7 audit L5, Task 9 brief amendment 2, review m5; a send answer
  /// can put the user's own outgoing request in the Requests folder).
  /// Task 9 audit L6: a stale `can_reply` false of such a row blocked
  /// removals; the thread's own refusal (CANNOT_MESSAGE) still sets it.
  ///
  /// [keepPeer]: the peer reference is taken only when the context has none
  /// (a row the repository read from the server must not replace one this
  /// run already holds, e.g. from the first page the pipeline itself read).
  ///
  /// A full row is a sight: a held acceptance sighting is forgotten when it
  /// does not say ACCEPTED. `requestAccepted` is a pure server fact: an
  /// ACCEPTED sight is held and settled whatever `can_reply` says
  /// (`can_reply` is false for a blocked or deleted peer and for every row
  /// of a user whose blocked-by list overflowed, fail-closed on the server;
  /// refusing to hold on it would bring the lost-sighting defect back for
  /// those users, and commits stay gated on [ConversationContext.canReply]).
  ///
  /// [fromList]: the row is from a `ListConversations` answer, which never
  /// raises `can_reply`; only a first-page header does. Since #1133 the list
  /// decides each row in the header's order (erased, then blocked, then
  /// liveness), so an inactive peer reads false in both; a list row is still
  /// not trusted to raise it, because a false from a header or from the
  /// thread's own refusal (CANNOT_MESSAGE) may be newer than the list page
  /// and carry what the list does not show.
  ///
  /// The caller is the repository's completion path, or a pipeline read
  /// right after its RPC: never inside a `runWrite` body, and never waiting
  /// ([onAcceptedSeen] and [onRowNoted] only queue).
  void note(
    pb.Conversation row, {
    bool peerOnly = false,
    bool keepPeer = false,
    bool fromList = false,
  }) {
    if (row.id.isEmpty) return;
    final c = of(row.id);
    if (row.hasPeer() &&
        row.peer.userId.isNotEmpty &&
        !(keepPeer && (c.peerUserId?.isNotEmpty ?? false))) {
      c.peerUserId = row.peer.userId;
    }
    if (peerOnly) return;
    c.fullSightSeen = true;
    if (row.state != ConversationState.CONVERSATION_STATE_ACCEPTED) {
      c.acceptedSightingHeld = false;
    }
    if (!fromList) {
      // A first-page header decides, up and down.
      c.canReply = row.canReply;
      c.canReplyLoweredByList = false;
    } else if (!row.canReply) {
      if (c.canReply) {
        c.canReply = false;
        c.canReplyLoweredByList = true;
      }
    } else if (!c.canReply) {
      if (c.canReplyLoweredByList) {
        // A false a list row set is undone by a list row.
        c.canReply = true;
        c.canReplyLoweredByList = false;
      } else if (!c.extraFirstPageUsed) {
        // A false from a header or a refusal is not undone by a list row
        // (the list page may predate it, and a refusal is not a list
        // fact): the thread reads one more first page, whose header
        // decides. At most once per run.
        c.extraFirstPageOwed = true;
      }
    }
    if (row.folder == Folder.FOLDER_REQUESTS) {
      c
        ..incomingRequest = true
        ..requestSeenInHeader =
            row.state != ConversationState.CONVERSATION_STATE_ACCEPTED;
    } else if (row.folder == Folder.FOLDER_INBOX) {
      c
        ..incomingRequest = false
        ..requestSeenInHeader = false;
    }
    // A row with no peer reference is no acceptance sight. (Before #1133 the
    // inbox listed the sender of a request whose recipient account was
    // erased as ACCEPTED while the thread header said REQUEST; the list now
    // keeps it REQUEST too, and this check stays so a peerless ACCEPTED row
    // still hands nothing over.) A sight already held is not handed over
    // again (the next catch-up applies it).
    if (row.state == ConversationState.CONVERSATION_STATE_ACCEPTED &&
        !c.acceptanceSettled &&
        !c.acceptedSightingHeld &&
        row.hasPeer() &&
        row.peer.userId.isNotEmpty) {
      onAcceptedSeen?.call(row.id);
    }
    // The removal queue and the directory follow the resulting `can_reply`
    // (a list row never raised it), not the row's own field.
    onRowNoted?.call(
      row.canReply == c.canReply
          ? row
          : (row.deepCopy()..canReply = c.canReply),
    );
  }

  /// The app resumed: no conversation's own engine hold is kept.
  void clearEngineHolds() {
    for (final c in _byId.values) {
      c.engineHoldUntil = null;
    }
  }

  /// Sign-out or a new vault.
  void clear() => _byId.clear();
}
