import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'session_memory_executor.dart';
import 'session_epoch.dart';

part 'app_database.g.dart';

/// Local cache of profiles (own profile + anyone looked up), so the client
/// can render instantly and only re-fetch what changed. This is the
/// "cheapest cache" the design calls for: every profile served from here is
/// a Firestore read (and a Cloud Run request) the API never sees.
@DataClassName('CachedProfile')
class ProfileCacheEntries extends Table {
  /// Firebase uid. Primary key.
  TextColumn get userId => text()();
  TextColumn get handle => text()();
  TextColumn get displayName => text()();
  TextColumn get bio => text().withDefault(const Constant(''))();
  TextColumn get avatarUrl => text().withDefault(const Constant(''))();
  TextColumn get avatarThumbUrl => text().withDefault(const Constant(''))();
  BoolColumn get isPrivate => boolean().withDefault(const Constant(false))();
  BoolColumn get verified => boolean().withDefault(const Constant(false))();
  BoolColumn get subscriptionVerified =>
      boolean().withDefault(const Constant(false))();
  IntColumn get followersCount => integer().withDefault(const Constant(0))();
  IntColumn get followingCount => integer().withDefault(const Constant(0))();
  IntColumn get postsCount => integer().withDefault(const Constant(0))();

  /// When this row was written, so callers can decide whether it is fresh
  /// enough to render without a refresh.
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {userId};
}

/// Local cache of the signed-in user's own `following` set,
/// so `FollowButton` and follow lists can render
/// "Following" instantly on a warm start, before `GetRelationships` or a
/// list RPC ever runs (the client is our cheapest cache — the cost-first
/// directive). Only ever holds the *current* signed-in user's own follows;
/// wiped on sign-out along with [ProfileCacheEntries] (see [clearAll]).
@DataClassName('CachedFollowing')
class FollowingCacheEntries extends Table {
  /// Uid of an account the signed-in user follows. Primary key.
  TextColumn get userId => text()();

  /// When this row was written, so it can be pruned or judged stale later.
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {userId};
}

/// One row of a cached timeline feed (posts-and-timeline): either a
/// post (serialized `PostView`) or a "gap" marker row that holds the
/// `gap_page_token` needed to fill the hole between newer and older cached
/// posts.
///
/// Rows sort by [sortKey] descending (newest first). For a post it is the
/// zero-padded 19-digit Snowflake `post_id` (text, never `int`: a 19-digit id
/// does not survive Dart-on-web numbers); for a gap it is the id just below
/// the oldest item above it, so the marker lands in the right position.
/// Wiped on sign-out with the rest of the cache ([AppDatabase.clearAll]).
@DataClassName('CachedTimelineItem')
class TimelineItemEntries extends Table {
  /// `home` or `user:{userId}:{posts|replies}` (see `FeedKey`).
  TextColumn get feedKey => text()();

  /// The `post_id` for a post row, `gap:{sortKey}` for a gap row. Together
  /// with [feedKey] this makes `post_id` unique per feed (dedupe on merge).
  TextColumn get itemKey => text()();
  TextColumn get sortKey => text()();

  /// Serialized `PostView`; null for a gap row.
  BlobColumn get payload => blob().nullable()();

  /// `gap_page_token`; null for a post row.
  TextColumn get gapToken => text().nullable()();

  /// For a post row that ended a fetched page: that page's
  /// `next_page_token`. Lets retention trim at a page boundary and resume
  /// scrolling from the cut.
  TextColumn get pageToken => text().nullable()();

  @override
  Set<Column> get primaryKey => {feedKey, itemKey};
}

/// Per-feed refresh state: the `since_token` of the last response and the
/// `next_page_token` below the oldest cached item. Tokens live 30 days
/// server-side, so they persist across days.
@DataClassName('CachedTimelineState')
class TimelineStateEntries extends Table {
  TextColumn get feedKey => text()();
  TextColumn get sinceToken => text().withDefault(const Constant(''))();

  /// Token for scrolling older than the oldest cached item; '' = none/end.
  TextColumn get olderPageToken => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {feedKey};
}

/// Ownership captured before scheduling a poll or refreshing a signed URL.
typedef ExportJob = ({String uid, int epoch, int generation, String exportId});

/// The signed-in user's pending/ready data export (account): just
/// the id and its lifetime, so "Download my data" can resume polling after
/// the screen or app was closed. Never holds the signed download URL. At most
/// one row; wiped on sign-out ([AppDatabase.clearAll]).
@DataClassName('SavedAccountExport')
class AccountExportEntries extends Table {
  TextColumn get exportId => text()();

  /// Firebase uid the export belongs to; another account never sees it.
  TextColumn get uid => text()();
  DateTimeColumn get requestedAt => dateTime()();

  /// Server `expireAt` (request time + 7 days); after it GetAccountExport
  /// answers NOT_FOUND (plan Q6).
  DateTimeColumn get expiresAt => dateTime()();

  @override
  Set<Column> get primaryKey => {exportId};
}

/// One row of the signed-in user's cached notification list.
/// A notification (serialized `Notification`) or a "gap" marker
/// holding the `gap_page_token` of a refresh gap. Rows sort by [sortKey]
/// descending: the zero-padded `created_at` microseconds, `|`, the id (a
/// collapsed like is rewritten in place with a newer `created_at`, so the id
/// is the identity and the key is rebuilt on every upsert). Wiped on sign-out
/// ([AppDatabase.clearAll]).
@DataClassName('CachedNotification')
class NotificationEntries extends Table {
  /// The notification id, or `gap:{sortKey}` for a gap row.
  TextColumn get itemKey => text()();
  TextColumn get sortKey => text()();

  /// Serialized `Notification`; null for a gap row.
  BlobColumn get payload => blob().nullable()();

  /// `gap_page_token`; null for a notification row.
  TextColumn get gapToken => text().nullable()();

  /// For a row that ended a fetched page: that page's `next_page_token`
  /// (lets retention trim at a page boundary and resume scrolling).
  TextColumn get pageToken => text().nullable()();

  @override
  Set<Column> get primaryKey => {itemKey};
}

/// The notification list's refresh state (at most one row, key `main`): the
/// `since_token` of the last response, the `next_page_token` below the oldest
/// cached row and the caller's `seen_at` (unread = `created_at > seen_at`).
@DataClassName('CachedNotificationState')
class NotificationStateEntries extends Table {
  TextColumn get stateKey => text()();
  TextColumn get sinceToken => text().withDefault(const Constant(''))();
  TextColumn get olderPageToken => text().withDefault(const Constant(''))();

  /// `seen_at` in microseconds since the epoch; null = never marked seen.
  IntColumn get seenAtMicros => integer().nullable()();

  /// This installation's random device id for RegisterDevice (stable until
  /// sign-out wipes the cache; '' = not generated yet). Never the FCM token.
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {stateKey};
}

/// One conversation of the signed-in user's cached inbox or requests list.
/// The serialized `Conversation` of the caller's entry.
/// Rows sort by [sortKey] descending (zero-padded `updated_at` microseconds,
/// `|`, the id), per [folder] (`Folder.value`: 1 inbox, 2 requests). Wiped on
/// sign-out ([AppDatabase.clearAll]).
@DataClassName('CachedConversation')
class ConversationEntries extends Table {
  /// 32-character lower-case hex id (opaque).
  TextColumn get conversationId => text()();
  IntColumn get folder => integer()();
  TextColumn get sortKey => text()();

  /// Serialized `Conversation`.
  BlobColumn get payload => blob()();

  @override
  Set<Column> get primaryKey => {conversationId};
}

/// One cached message: the newest 200 per conversation.
/// Rows sort by [sortKey] descending (zero-padded `created_at` microseconds,
/// `|`, the id). The payload is a serialized `Message`: it carries `from_self`
/// and no sender uid (D5). Wiped on sign-out ([AppDatabase.clearAll]).
@DataClassName('CachedMessage')
class MessageEntries extends Table {
  TextColumn get conversationId => text()();
  TextColumn get messageId => text()();
  TextColumn get sortKey => text()();

  /// Serialized `Message`.
  BlobColumn get payload => blob()();

  /// For a row that ended a fetched page: that page's `next_page_token`
  /// (lets the 200-row trim cut at a page boundary and resume scrolling).
  TextColumn get pageToken => text().nullable()();

  @override
  Set<Column> get primaryKey => {conversationId, messageId};
}

/// Refresh state of one cached messaging list: the `since_token` of the last
/// response and the `next_page_token` below the oldest cached row. [stateKey]
/// is `inbox`, `requests` or `thread:{conversationId}`. Tokens live 30 days
/// server-side. Wiped on sign-out ([AppDatabase.clearAll]).
@DataClassName('CachedMessagingState')
class MessagingStateEntries extends Table {
  TextColumn get stateKey => text()();
  TextColumn get sinceToken => text().withDefault(const Constant(''))();

  /// Token for scrolling older than the oldest cached row; '' = none/end.
  TextColumn get olderPageToken => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();

  /// Last known pending message-request count, on the `inbox` row only (v8).
  /// Null = never received (unknown), which is not the same as 0.
  IntColumn get requestCount => integer().nullable()();

  @override
  Set<Column> get primaryKey => {stateKey};
}

/// Prefix of the [MessagingStateEntries] keys that each hold one conversation
/// id the device has seen as end-to-end encrypted ("ever encrypted": an id
/// only, never content). Conversation ids do not change with `public_ids`, so
/// [AppDatabase.clearIdBearingCache] keeps these; [AppDatabase.clearAll] removes
/// them with the rest of the account's cache.
const kEverEncryptedStatePrefix = 'enc:';

/// Prefix of the [AppSettingEntries] keys that hold data derived from one
/// account's graph (for example the cached "Who to follow" list). Unlike the
/// other device settings these are wiped on sign-out ([AppDatabase.clearAll]),
/// so the next user on a shared device never sees them and a deleted account
/// leaves nothing behind (the privacy rule).
const kAccountSettingPrefix = 'account:';

/// The uid whose data the cache tables hold (L-4). It is an account
/// setting, so [AppDatabase.clearAll] removes it with the data it describes.
const kCacheOwnerKey = '${kAccountSettingPrefix}owner';

/// The user id the server sent for the caller in the last `GetMe` (the own
/// profile row of the cache is keyed by it; the Firebase uid is not that key
/// once `public_ids` is on). An account setting: wiped with the cache.
const kOwnUserIdKey = '${kAccountSettingPrefix}own_user_id';

/// What the cache holds ids of: `1` the server-issued ids were public ids
/// (`public_ids` on), `0` they were Firebase uids (off), `-` the cache was just
/// claimed (nothing id-bearing in it yet). Absent on a cache older than this
/// marker: it was filled while the flag was off. An account setting, so
/// [AppDatabase.clearAll] removes it with the data it describes. See
/// `PublicIdTransition`.
const kPublicIdsSeenKey = '${kAccountSettingPrefix}public_ids';

/// Prefix of the account settings that hold ids of other users ("Who to
/// follow"). The other account settings (recent searches, the plan form
/// memory) are the user's own content and survive a `public_ids` flip.
const kIdBearingSettingPrefix = '${kAccountSettingPrefix}suggestions:';

/// A device-level setting (key -> value text), e.g. the appearance choice.
///
/// Unlike every other table this one is **not** wiped on sign-out
/// ([AppDatabase.clearAll]): it describes the device, not the account, and
/// holds no personal data (the privacy rule is about user data). The one
/// exception is a key that starts with [kAccountSettingPrefix]: that is
/// account-derived data and is wiped on sign-out.
@DataClassName('DeviceSetting')
class AppSettingEntries extends Table {
  TextColumn get settingKey => text()();
  TextColumn get settingValue => text()();

  @override
  Set<Column> get primaryKey => {settingKey};
}

/// One unsent post kept on the device: text, poll,
/// reply audience and disclosure labels; never photos or GIFs. Unlike every
/// other account table this one is **not** wiped by [AppDatabase.clearAll]:
/// the owner may sign out and back in and expects the draft (F7). Every read
/// and write is filtered by [uid], so another account on the device never sees
/// it; `DraftsRepository.deleteAll` removes one uid's rows when that account
/// is deleted or chooses "Delete them" at sign-out. The primary key is
/// `{uid, draftId}` (schema v11, I-1): a draft id is random, but even a
/// clash or a crafted id can never overwrite another account's row. Only
/// `DraftsRepository` reads and writes it.
@DataClassName('ComposerDraftRow')
class ComposerDraftEntries extends Table {
  /// Opaque random id, unique per account on the device (the key is
  /// `{uid, draftId}`).
  TextColumn get draftId => text()();

  /// Firebase uid of the author.
  TextColumn get uid => text()();

  /// The post text (named so it does not shadow drift's `text()`).
  TextColumn get draftText => text()();

  /// JSON `{"c": [choices], "d": minutes}`; '' = no poll.
  TextColumn get pollJson => text().withDefault(const Constant(''))();

  /// JSON of the plan the post shares (`DraftPlan`); '' = none.
  TextColumn get planJson => text().withDefault(const Constant(''))();

  /// `ReplyAudience.name`.
  TextColumn get replyPolicy =>
      text().withDefault(const Constant('everyone'))();
  BoolColumn get paidPartnership =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get madeWithAi => boolean().withDefault(const Constant(false))();

  /// The community the post was going into; '' = Everyone.
  TextColumn get communityId => text().withDefault(const Constant(''))();

  /// The wire value of the post's `ContentLabel`; 0 = none.
  IntColumn get contentLabel => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// The send in flight or lost: the
  /// idempotency key claimed for the last send of this draft, null when no
  /// send is pending. Written only by `DraftsRepository.claimSend` and cleared
  /// by `clearSend`; never touches [updatedAt]. Not personal data and
  /// never logged.
  TextColumn get sendKey => text().nullable()();

  /// `post` or `schedule`: which RPC [sendKey] belongs to (the two have
  /// separate key spaces on the server).
  TextColumn get sendKind => text().nullable()();

  /// The publish time of a pending `schedule` send, UTC.
  DateTimeColumn get sendPublishAt => dateTime().nullable()();

  /// When [sendKey] was first minted; the 23 h window runs from here and is
  /// never refreshed by a reuse.
  DateTimeColumn get sendStartedAt => dateTime().nullable()();

  /// `uid` first, so the index also answers every "this account's drafts" query.
  @override
  Set<Column> get primaryKey => {uid, draftId};
}

/// One post the caller opened on this device (the History tab of the
/// Bookmarks screen, `bookmark_history`). Device-only: never sent to the
/// server. Keyed `{uid, postId}`; the newest [openedAtMs] first, at most 100
/// rows per uid (the repository prunes). Every read and write is filtered by
/// [uid]; [AppDatabase.clearAll] wipes the table on sign-out.
@DataClassName('PostHistoryRow')
class PostHistoryEntries extends Table {
  TextColumn get uid => text()();
  TextColumn get postId => text()();

  /// Milliseconds since the epoch, UTC. Integer on purpose: two opens in the
  /// same second keep their order.
  IntColumn get openedAtMs => integer()();

  @override
  Set<Column> get primaryKey => {uid, postId};
}

/// A post that could not be sent yet (waiting for a connection, or failed)
/// kept on the device so it can come back as "Not sent" after the app
/// restarts (schema v15). Device-only, never sent to the server. Keyed
/// `{uid, postId}` and filtered by uid on every read and write, so another
/// account never sees it; sign-out ([AppDatabase.clearAll]), Dismiss, a
/// successful send and Settings' "Delete unsent posts" remove it, and the
/// launch purge removes every row whose uid is not the signed-in user or that
/// is older than the 23 hour idempotency window. Only `UnsentPostsStore`
/// reads and writes it. The photos live in [UnsentPostPhotoEntries].
@DataClassName('UnsentPostRow')
class UnsentPostEntries extends Table {
  TextColumn get uid => text()();

  /// Opaque id of the post (the sender's id for it), unique per account.
  TextColumn get postId => text()();

  /// The post text.
  TextColumn get postText => text().withDefault(const Constant(''))();

  /// JSON `{"c": [choices], "d": minutes}`; '' = no poll.
  TextColumn get pollJson => text().withDefault(const Constant(''))();

  /// `ReplyAudience.name`.
  TextColumn get replyAudience =>
      text().withDefault(const Constant('everyone'))();

  /// The wire value of the reply policy the send uses.
  IntColumn get policyValue => integer().withDefault(const Constant(0))();

  /// The wire value of the post's `ContentLabel`; 0 = none. Part of what the
  /// server compares under [sendKey].
  IntColumn get contentLabel => integer().withDefault(const Constant(0))();
  TextColumn get communityId => text().withDefault(const Constant(''))();
  TextColumn get beaconId => text().withDefault(const Constant(''))();
  BoolColumn get isGif => boolean().withDefault(const Constant(false))();

  /// The attachment is a video (its messages say video, not photos; kept on
  /// the post because shed attachments leave no rows behind).
  BoolColumn get isVideo => boolean().withDefault(const Constant(false))();

  /// The unsent-post (draft) row this send belongs to, when it has one.
  TextColumn get draftId => text().nullable()();
  TextColumn get deleteDraftId => text().nullable()();

  /// The viewer's own author snapshot (serialized), for the row's avatar.
  BlobColumn get authorBytes => blob()();

  /// The idempotency key of the send, with its first use and flags, so a
  /// restored post sends under the same key (never twice).
  TextColumn get sendKey => text().nullable()();
  DateTimeColumn get keyStartedAt => dateTime().nullable()();
  BoolColumn get keyUsed => boolean().withDefault(const Constant(false))();
  BoolColumn get keyAmbiguous => boolean().withDefault(const Constant(false))();
  BoolColumn get claimReused => boolean().withDefault(const Constant(false))();

  /// How the send last ended, so a restored row says the same: the error copy
  /// (null while waiting), whether Retry is offered, whether the server wants
  /// a verified email, and what the server refused (a bit mask: 1 community,
  /// 2 plan, 4 poll, 8 audience, 16 photos) that Edit takes out.
  TextColumn get errorText => text().nullable()();
  BoolColumn get canRetry => boolean().withDefault(const Constant(true))();
  BoolColumn get needsVerify => boolean().withDefault(const Constant(false))();
  IntColumn get clearFlags => integer().withDefault(const Constant(0))();

  /// False when the photos were not kept (over the size cap, or the web):
  /// the restored post then has its text only.
  BoolColumn get photosKept => boolean().withDefault(const Constant(true))();
  IntColumn get photoCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {uid, postId};
}

/// The processed bytes of one photo of an [UnsentPostEntries] row: the
/// re-encoded full image, its thumbnail and the values upload needs; never the
/// original file. Keyed `{uid, postId, position}`.
@DataClassName('UnsentPostPhotoRow')
class UnsentPostPhotoEntries extends Table {
  TextColumn get uid => text()();
  TextColumn get postId => text()();
  IntColumn get position => integer()();
  BlobColumn get fullBytes => blob()();
  BlobColumn get thumbBytes => blob()();
  IntColumn get width => integer()();
  IntColumn get height => integer()();
  TextColumn get fullMd5 => text()();
  TextColumn get thumbMd5 => text()();
  TextColumn get blurhash => text()();
  TextColumn get contentType => text()();
  TextColumn get thumbContentType => text().withDefault(const Constant(''))();
  IntColumn get videoLabels => integer().withDefault(const Constant(0))();
  TextColumn get altText => text().withDefault(const Constant(''))();

  /// The media id of this photo's finished upload, '' while not uploaded.
  TextColumn get mediaId => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {uid, postId, position};
}

@DriftDatabase(
  tables: [
    ProfileCacheEntries,
    FollowingCacheEntries,
    TimelineItemEntries,
    TimelineStateEntries,
    AccountExportEntries,
    NotificationEntries,
    NotificationStateEntries,
    ConversationEntries,
    MessageEntries,
    MessagingStateEntries,
    AppSettingEntries,
    ComposerDraftEntries,
    PostHistoryEntries,
    UnsentPostEntries,
    UnsentPostPhotoEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : this._onDisk(executor, kCacheDatabaseName, _WebStorageRecord());

  /// The on-disk cache under another [name]: device tests that must not
  /// touch the app's own cache. Opens exactly as the default constructor.
  @visibleForTesting
  AppDatabase.named(String name)
    : this._onDisk(null, name, _WebStorageRecord());

  AppDatabase._onDisk(QueryExecutor? executor, String name, this._webStorage)
    : keepsNothing = false,
      _temporary = false,
      super(executor ?? _openConnection(name, _webStorage));

  /// SQLite fallback when opening the device cache failed.
  AppDatabase.inMemory(super.executor)
    : keepsNothing = false,
      _temporary = true,
      _webStorage = _WebStorageRecord();

  final bool _temporary;

  bool get sessionOnly =>
      _temporary || webStorage == WasmStorageImplementation.inMemory;

  /// Test-only in-memory database.
  AppDatabase.forTesting(super.executor)
    : keepsNothing = false,
      _temporary = false,
      _webStorage = _WebStorageRecord();

  /// A cache with no sqlite behind it ([sessionMemoryExecutor]): start-up's
  /// last resort when no sqlite database can be used at all, e.g. on the web
  /// when `sqlite3.wasm` cannot be loaded (see `openCacheDatabase`). Rows
  /// live in Dart memory for this run only, so feeds, notifications and
  /// messages show what the server returned; nothing is kept past it.
  AppDatabase.keepingNothing()
    : keepsNothing = true,
      _temporary = true,
      _webStorage = _WebStorageRecord(),
      super(sessionMemoryExecutor());

  final _WebStorageRecord _webStorage;

  /// On the web, the storage drift chose for this cache (reported by
  /// `DriftWebOptions.onResult` once the database has opened); null before
  /// that, on native, and for every other constructor. Only recorded: it
  /// changes nothing about how the cache opens or falls back. The vault
  /// reads it to decide whether its markers here are durable.
  WasmStorageImplementation? get webStorage => _webStorage.value;

  /// True for [AppDatabase.keepingNothing]: nothing is kept beyond this run
  /// and the store is the minimal pure-Dart one, so the composer treats
  /// drafts as off (a draft the user expects to find again would be lost on
  /// reload).
  final bool keepsNothing;

  /// The one session epoch every cache writer checks inside its write
  /// transaction; ended on sign-out before [clearAll].
  final SessionEpoch sessionEpoch = SessionEpoch();

  @override
  int get schemaVersion => 19;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v1 -> v2 (graph): additive table, no data migration needed.
      if (from < 2) {
        await m.createTable(followingCacheEntries);
      }
      // v2 -> v3 (posts): additive timeline tables.
      if (from < 3) {
        await m.createTable(timelineItemEntries);
        await m.createTable(timelineStateEntries);
      }
      // v3 -> v4 (account): the pending data export.
      if (from < 4) {
        await m.createTable(accountExportEntries);
      }
      // v4 -> v5 (notifications): the cached notification list.
      if (from < 5) {
        await m.createTable(notificationEntries);
        await m.createTable(notificationStateEntries);
      }
      // v5 -> v6 (UI wave): device-level settings (appearance).
      if (from < 6) {
        await m.createTable(appSettingEntries);
      }
      // v6 -> v7 (UI wave): the cached direct-message inbox, threads
      // and their tokens.
      if (from < 7) {
        await m.createTable(conversationEntries);
        await m.createTable(messageEntries);
        await m.createTable(messagingStateEntries);
      }
      // v7 -> v8: the last known message-request count. A database
      // older than v7 just got the table above, already with the column.
      if (from == 7) {
        await _addColumnIfMissing(
          m,
          messagingStateEntries,
          messagingStateEntries.requestCount,
        );
      }
      // v8 -> v9: unsent posts, kept per uid across sign-out.
      if (from < 9) {
        await m.createTable(composerDraftEntries);
      }
      // v9 -> v10: the pending send key. A database older than v9 just
      // got the table above, already with the columns, so only v9 adds them.
      if (from == 9) {
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.sendKey,
        );
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.sendKind,
        );
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.sendPublishAt,
        );
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.sendStartedAt,
        );
      }
      // v11 -> v12: the community a draft was going into. Added
      // BEFORE the rebuild below, which copies every current column by name
      // and so needs it in the old table too. A database older than v9 just
      // got the table above in its current shape.
      if (from >= 9 && from < 12) {
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.communityId,
        );
      }
      // v17 -> v18: a draft keeps the plan it shares. A database older than
      // v9 got the table above, already with the column. Before the rebuild
      // below, which copies every column.
      if (from >= 9 && from < 18) {
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.planJson,
        );
      }
      // v18 -> v19: a draft keeps its content label (as v18 above).
      if (from >= 9 && from < 19) {
        await _addColumnIfMissing(
          m,
          composerDraftEntries,
          composerDraftEntries.contentLabel,
        );
      }
      // v10 -> v11 (I-1): the drafts key becomes {uid, draftId}. The
      // table is rebuilt with every column copied by name (the send key
      // columns included). A database older than v9 just got the table above
      // in its v11 shape, so only v9 and v10 are rebuilt (v9 after the
      // columns it was missing were added).
      if (from >= 9 && from < 11) {
        await m.alterTable(TableMigration(composerDraftEntries));
      }
      // v12 -> v13: cache the server-authoritative subscription verification
      // entitlement so offline profile renders preserve the same badge state.
      if (from < 13) {
        await _addColumnIfMissing(
          m,
          profileCacheEntries,
          profileCacheEntries.subscriptionVerified,
        );
      }
      // v13 -> v14 (bookmark history): the device-only list of posts the
      // caller opened. Additive table, nothing to migrate.
      if (from < 14) {
        await m.createTable(postHistoryEntries);
      }
      // v14 -> v15 (offline send queue): the device-only unsent posts and
      // their processed photo bytes. Additive tables, nothing to migrate.
      if (from < 15) {
        await m.createTable(unsentPostEntries);
        await m.createTable(unsentPostPhotoEntries);
      }
      // Earlier upgrades created the table from the current schema above.
      if (from == 15) {
        await _addColumnIfMissing(
          m,
          unsentPostPhotoEntries,
          unsentPostPhotoEntries.videoLabels,
        );
      }
      // v16 -> v17: an unsent post records that its attachment is a video.
      if (from >= 15 && from < 17) {
        await _addColumnIfMissing(
          m,
          unsentPostEntries,
          unsentPostEntries.isVideo,
        );
      }
      // v18 -> v19: and an unsent post its content label.
      if (from >= 15 && from < 19) {
        await _addColumnIfMissing(
          m,
          unsentPostEntries,
          unsentPostEntries.contentLabel,
        );
      }
    },
  );

  /// Adds [column] to [table] unless the table already has it. A database
  /// stamped with an older version can already hold a newer column (a local
  /// build made before the version bump); adding it again throws, the open
  /// fails, and the app runs on an in-memory cache that also keeps the
  /// encrypted vault's markers from persisting, so the vault never opens.
  Future<void> _addColumnIfMissing(
    Migrator m,
    TableInfo<Table, dynamic> table,
    GeneratedColumn<Object> column,
  ) async {
    final existing = await customSelect(
      'PRAGMA table_info("${table.actualTableName}")',
    ).get();
    if (existing.any((row) => row.read<String>('name') == column.name)) {
      return;
    }
    await m.addColumn(table, column);
  }

  // Shared across screens. A request can finish after its screen closes.
  int _exportGeneration = 0;
  int get exportGeneration => _exportGeneration;
  int advanceExportGeneration() => ++_exportGeneration;

  // Export ownership always requires an exact epoch, even for callers
  // passing the cache's unguarded sentinel.
  bool _currentExport(int epoch, int generation) =>
      epoch == sessionEpoch.value && generation == _exportGeneration;

  /// Read and purge in one transaction so a late read cannot delete a
  /// replacement user's row.
  Future<SavedAccountExport?> savedExport(String uid) {
    final epoch = sessionEpoch.value;
    final generation = _exportGeneration;
    return transaction(() async {
      if (!_currentExport(epoch, generation)) return null;
      final row = await select(accountExportEntries).getSingleOrNull();
      if (row == null || !_currentExport(epoch, generation)) return null;
      if (row.uid == uid) return row;
      await (delete(accountExportEntries)..where(
            (t) => t.uid.equals(row.uid) & t.exportId.equals(row.exportId),
          ))
          .go();
      return null;
    });
  }

  /// Replaces the saved export (one row). Guarded like every cache write.
  Future<void> saveExport({
    required String exportId,
    required String uid,
    required DateTime requestedAt,
    required DateTime expiresAt,
    required int epoch,
    int? generation,
  }) {
    if (epoch != sessionEpoch.value) return Future.value();
    final request = generation ?? advanceExportGeneration();
    return transaction(() async {
      if (!_currentExport(epoch, request)) return;
      await delete(accountExportEntries).go();
      await into(accountExportEntries).insert(
        AccountExportEntriesCompanion.insert(
          exportId: exportId,
          uid: uid,
          requestedAt: requestedAt,
          expiresAt: expiresAt,
        ),
      );
    });
  }

  /// Polls may only mutate the row they started with. A missing row must
  /// never be recreated by a late expiry update.
  Future<bool> updateExportExpiry(ExportJob job, DateTime expiresAt) =>
      transaction(() async {
        if (!_currentExport(job.epoch, job.generation)) return false;
        final count =
            await (update(accountExportEntries)..where(
                  (t) =>
                      t.uid.equals(job.uid) & t.exportId.equals(job.exportId),
                ))
                .write(
                  AccountExportEntriesCompanion(expiresAt: Value(expiresAt)),
                );
        return count == 1;
      });

  Future<bool> clearSavedExport(ExportJob job) => transaction(() async {
    if (!_currentExport(job.epoch, job.generation)) return false;
    final count =
        await (delete(accountExportEntries)..where(
              (t) => t.uid.equals(job.uid) & t.exportId.equals(job.exportId),
            ))
            .go();
    return count == 1;
  });

  Future<CachedProfile?> profileByUserId(String userId) {
    return (select(
      profileCacheEntries,
    )..where((t) => t.userId.equals(userId))).getSingleOrNull();
  }

  /// Handles are unique case-insensitively, so the lookup is too.
  Future<CachedProfile?> profileByHandle(String handle) {
    return (select(profileCacheEntries)
          ..where((t) => t.handle.lower().equals(handle.toLowerCase()))
          ..limit(1))
        .getSingleOrNull();
  }

  /// Guarded writes: the write is dropped when the session ended since
  /// [epoch] was read (see [SessionEpoch]); pass [SessionEpoch.unguarded] to
  /// bypass on purpose.
  Future<void> upsertProfile(
    ProfileCacheEntriesCompanion entry, {
    required int epoch,
  }) {
    return transaction(() async {
      if (!sessionEpoch.allowsCache(epoch)) return;
      await into(profileCacheEntries).insertOnConflictUpdate(entry);
    });
  }

  /// All uids the signed-in user is cached as following.
  Future<List<String>> cachedFollowingIds() async {
    final rows = await select(followingCacheEntries).get();
    return [for (final row in rows) row.userId];
  }

  Future<void> upsertFollowing(String userId, {required int epoch}) {
    return transaction(() async {
      if (!sessionEpoch.allowsCache(epoch)) return;
      await into(followingCacheEntries).insertOnConflictUpdate(
        FollowingCacheEntriesCompanion.insert(
          userId: userId,
          cachedAt: DateTime.now(),
        ),
      );
    });
  }

  Future<void> removeFollowing(String userId, {required int epoch}) {
    return transaction(() async {
      if (!sessionEpoch.allowsCache(epoch)) return;
      await (delete(
        followingCacheEntries,
      )..where((t) => t.userId.equals(userId))).go();
    });
  }

  /// Serialized payload bytes in the local message cache.
  Future<int> cachedMessageBytes() async {
    if (keepsNothing) return 0;
    final row = await customSelect(
      'SELECT COALESCE(SUM(length(payload)), 0) AS bytes FROM message_entries',
      readsFrom: {messageEntries},
    ).getSingle();
    return row.read<int>('bytes');
  }

  /// The device setting [key], or null when it was never set.
  Future<String?> readSetting(String key) async {
    final row = await (select(
      appSettingEntries,
    )..where((t) => t.settingKey.equals(key))).getSingleOrNull();
    return row?.settingValue;
  }

  /// Sets the device setting [key]. Unguarded on purpose: it is not account
  /// data, so a sign-out in between cannot leak anything.
  Future<void> writeSetting(String key, String value) {
    return into(appSettingEntries).insertOnConflictUpdate(
      AppSettingEntriesCompanion.insert(settingKey: key, settingValue: value),
    );
  }

  /// Removes the device setting [key] (no-op when absent). For settings keyed
  /// by an account (e.g. the push opt-in "Not now"), when that account is
  /// deleted.
  Future<void> deleteSetting(String key) {
    return (delete(
      appSettingEntries,
    )..where((t) => t.settingKey.equals(key))).go();
  }

  /// Sets an id-bearing account setting ([key] starts with
  /// [kIdBearingSettingPrefix]). Guarded by the cache generation
  /// ([SessionEpoch.cacheValue]), so it is dropped by a sign-out and by a
  /// `public_ids` flip alike.
  Future<void> writeIdBearingSetting(
    String key,
    String value, {
    required int epoch,
  }) {
    assert(key.startsWith(kIdBearingSettingPrefix));
    return transaction(() async {
      if (!sessionEpoch.allowsCache(epoch)) return;
      await into(appSettingEntries).insertOnConflictUpdate(
        AppSettingEntriesCompanion.insert(settingKey: key, settingValue: value),
      );
    });
  }

  /// Sets an account-derived setting ([key] starts with
  /// [kAccountSettingPrefix]). Guarded like every cache write: dropped when the
  /// session ended since [epoch] was read, so a response of a signed-out user
  /// can never land after [clearAll] wiped it.
  Future<void> writeAccountSetting(
    String key,
    String value, {
    required int epoch,
  }) {
    assert(key.startsWith(kAccountSettingPrefix));
    return transaction(() async {
      if (!sessionEpoch.allows(epoch)) return;
      await into(appSettingEntries).insertOnConflictUpdate(
        AppSettingEntriesCompanion.insert(settingKey: key, settingValue: value),
      );
    });
  }

  /// Makes the cache belong to [uid] (L-4), before any cache read.
  ///
  /// The wipe on sign-out can be missed (the process dies first, or the auth
  /// stream goes from one user straight to another), so the cache says whose it
  /// is. When the owner stamp differs from [uid], or there is none, the session
  /// epoch ends (late writes of the old session are dropped), every cache table
  /// is cleared and the stamp is written, all in one transaction. A null [uid]
  /// (nobody signed in) wipes a cache that still carries a stamp. Returns true
  /// when it wiped.
  Future<bool> claimCacheFor(String? uid) async {
    final stamp = await readSetting(kCacheOwnerKey);
    if (uid == null ? stamp == null : stamp == uid) return false;
    sessionEpoch.end();
    await transaction(() async {
      await clearAll();
      if (uid != null) {
        await writeSetting(kCacheOwnerKey, uid);
        // Nothing id-bearing is cached yet: the first flag set seen is not a
        // transition (`PublicIdTransition`).
        await writeSetting(kPublicIdsSeenKey, '-');
      }
    });
    return true;
  }

  /// Wipes what holds ids of the wrong kind after `public_ids` flipped for the
  /// signed-in account, and nothing else: cached profiles and follows,
  /// timelines, notifications, conversations and messages (all rows and their
  /// paging tokens) and the "Who to follow" setting. Kept on purpose: drafts,
  /// unsent posts and their photos, the opened-posts history, the saved data
  /// export, recent searches, the plan form memory, the notification `seen_at`
  /// and push device id, the cache owner stamp and every device setting. Unlike [clearAll] this is not a sign-out.
  ///
  /// Nothing to neutralise in the kept tables: the opened-posts history holds
  /// only `{uid, postId, openedAt}` (the History tab hydrates posts afresh),
  /// drafts hold text, and the unsent posts' own author snapshot is re-stamped
  /// by `PostSender.restampAuthor` after the flip.
  Future<void> clearIdBearingCache() async {
    await transaction(() async {
      await delete(profileCacheEntries).go();
      await delete(followingCacheEntries).go();
      await delete(timelineItemEntries).go();
      await delete(timelineStateEntries).go();
      await delete(notificationEntries).go();
      // The paging tokens go with the rows they point into; `seen_at` and the
      // push device id are not ids of users and stay (a new device id would
      // register this installation twice).
      await update(notificationStateEntries).write(
        const NotificationStateEntriesCompanion(
          sinceToken: Value(''),
          olderPageToken: Value(''),
        ),
      );
      await delete(conversationEntries).go();
      await delete(messageEntries).go();
      await (delete(
            messagingStateEntries,
          )..where((t) => t.stateKey.like('$kEverEncryptedStatePrefix%').not()))
          .go();
      await (delete(
        appSettingEntries,
      )..where((t) => t.settingKey.like('$kIdBearingSettingPrefix%'))).go();
    });
  }

  /// Wipes all cached data. Called on sign-out so the next user on a shared
  /// device never sees a stale profile or follow list (privacy
  /// rule). Device settings ([AppSettingEntries]) are kept on purpose,
  /// except the account-derived ones under [kAccountSettingPrefix].
  /// Unsent posts ([ComposerDraftEntries]) are kept too, scoped by uid (F7).
  Future<void> clearAll() async {
    await transaction(() async {
      await delete(profileCacheEntries).go();
      await delete(followingCacheEntries).go();
      await delete(timelineItemEntries).go();
      await delete(timelineStateEntries).go();
      await delete(accountExportEntries).go();
      await delete(notificationEntries).go();
      await delete(notificationStateEntries).go();
      await delete(conversationEntries).go();
      await delete(messageEntries).go();
      await delete(messagingStateEntries).go();
      await delete(postHistoryEntries).go();
      // Unsent photos belong to the signed-in account: nothing stays.
      await delete(unsentPostPhotoEntries).go();
      await delete(unsentPostEntries).go();
      await (delete(
        appSettingEntries,
      )..where((t) => t.settingKey.like('$kAccountSettingPrefix%'))).go();
    });
  }

  // These two files must be built/copied into `app/web/` before a web
  // release build — see the "manual steps" note in the Phase 0 report.
  // Root-absolute: with path URLs the page can be /post/<id>, and
  // the main-thread fallback resolves these against the page URL.
  static final Uri sqlite3WasmUri = Uri.parse('/sqlite3.wasm');
  static final Uri driftWorkerUri = Uri.parse('/drift_worker.js');

  static QueryExecutor _openConnection(
    String name,
    _WebStorageRecord webStorage,
  ) {
    return driftDatabase(
      name: name,
      web: DriftWebOptions(
        sqlite3Wasm: sqlite3WasmUri,
        driftWorker: driftWorkerUri,
        // Recording only (it replaces drift_flutter's default handler, which
        // only printed missing browser features).
        onResult: (result) => webStorage.value = result.chosenImplementation,
      ),
      native: const DriftNativeOptions(),
    );
  }
}

/// The app's cache database name.
const String kCacheDatabaseName = 'dzeroth';

class _WebStorageRecord {
  WasmStorageImplementation? value;
}
