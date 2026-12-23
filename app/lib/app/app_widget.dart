import 'dart:async';

import '../features/premium/domain/subscription_repository.dart';
import '../features/premium/presentation/bloc/subscription_cubit.dart';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, setEquals;
import 'package:material_ui/material_ui.dart';

import '../features/articles/data/article_local_drafts.dart';
import '../features/articles/domain/articles_repository.dart';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/network/service_paused_cubit.dart';
import '../shared/widgets/post/media/feed_autoplay.dart';
import '../shared/widgets/post/media/video_dock.dart';
import '../shared/widgets/post/media/video_dock_overlay.dart';
import '../shared/widgets/primitives/overlays/mobile_data_warning_sheet.dart';
import '../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../core/router/app_router.dart';
import '../core/router/screen_names.dart';
import '../core/session/account_session_reset.dart';
import '../core/session/public_id_transition.dart';
import '../core/session/user_ids.dart';
import '../features/posts/domain/viewer_author_snapshot.dart';
import '../core/share/share_links.dart';
import '../core/storage/app_database.dart';
import '../core/telemetry/telemetry_consent_cubit.dart';
import '../core/telemetry/telemetry_consent_store.dart';
import '../core/theme/app_theme.dart';
import '../core/network/network_type_service.dart';
import '../core/theme/text_size_cubit.dart';
import '../core/theme/theme_mode_cubit.dart';
import '../core/telemetry/telemetry_device_forget.dart';
import '../core/telemetry/usage_reporter.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart' show VaultStatus;
import '../core/widgets/shell/explore_retap_signal.dart';
import '../core/widgets/shell/home_retap_signal.dart';
import '../core/widgets/states/service_paused_view.dart';
import '../core/widgets/layout/tablet_modal.dart';
import '../features/account/data/account_repository.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/auth/domain/auth_failure.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_event.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/auth/presentation/widgets/signing_out_overlay.dart';
import '../features/engagement/data/bookmarks_repository.dart';
import '../features/engagement/data/engagement_repository.dart';
import '../features/engagement/domain/impression_tracker.dart';
import '../features/engagement/data/likes_repository.dart';
import '../features/beacons/data/beacons_repository.dart';
import '../features/beacons/data/database_plan_form_store.dart';
import '../features/beacons/domain/plan_quick_start.dart';
import '../features/location/data/location_repository.dart';
import '../features/beacons/presentation/bloc/happening_nearby_session.dart';
import '../features/beacons/presentation/bloc/plans_session.dart';
import '../features/beacons/presentation/widgets/cards/happening_nearby_card.dart'
    show kHappeningNearbyFlags;
import '../features/creator_insights/data/creator_insights_repository.dart';
import '../features/communities/data/communities_repository.dart';
import '../features/lists/data/home_tabs_repository.dart';
import '../features/lists/data/lists_repository.dart';
import '../features/engagement/data/poll_repository.dart';
import '../features/engagement/presentation/bloc/bookmarks_cubit.dart';
import '../features/engagement/presentation/bloc/engagement_cubit.dart';
import '../features/engagement/presentation/bloc/poll_cubit.dart';
import '../features/graph/data/graph_repository.dart';
import '../features/graph/data/suggestions_repository.dart';
import '../features/graph/presentation/bloc/suggestions_cubit.dart';
import '../features/media/data/image/gif_source.dart';
import '../features/media/data/image/image_picker_service.dart';
import '../features/media/data/image/recent_photos_source.dart';
import '../features/media/data/image/image_processor_factory.dart';
import '../features/media/data/upload/media_repository.dart';
import '../features/media/domain/image_processor.dart';
import '../features/media/domain/quality_aware_image_processor.dart';
import '../features/settings/presentation/bloc/undo_send_cubit.dart';
import '../features/settings/presentation/bloc/data_usage_cubit.dart';
import '../features/messages/data/messaging_repository.dart';
import '../features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import '../features/messages/domain/e2ee/device/encryption_access.dart';
import '../features/messages/domain/e2ee/device/encryption_device.dart';
import '../core/feature_flags/feature_flags.dart' show needsUpdateFor;
import '../features/messages/domain/messaging_feature_flag.dart';
import '../features/messages/groups/domain/group_chats.dart';
import '../features/messages/domain/chat_images.dart';
import '../features/messages/domain/chat_files.dart';
import '../features/messages/data/video/device_chat_video_picker.dart';
import '../features/messages/domain/chat_media_sends.dart';
import '../features/messages/domain/chat_videos.dart';
import '../features/messages/domain/voice_messages.dart';
import '../features/messages/domain/history/message_backup.dart';
import '../features/messages/domain/history/message_history.dart';
import 'chat_media_wiring.dart';
import '../features/messages/presentation/bloc/conversations_session.dart';
import '../features/messages/presentation/widgets/foreground_message_banner.dart';
import '../features/messages/presentation/e2ee/encryption_status.dart';
import '../features/settings/presentation/reset_encryption_screen.dart'
    show ResetEncryptionHolder;
import '../features/search/data/recent_searches_store.dart';
import '../features/search/data/search_repository.dart';
import '../features/rankings/data/rankings_board_store.dart';
import '../features/rankings/data/rankings_repository.dart';
import '../features/rankings/presentation/bloc/rankings_cubit.dart';
import '../features/stories/data/stories_repository.dart';
import '../features/search/domain/explore_feed.dart';
import '../features/search/presentation/bloc/trends_cubit.dart';
import '../features/messages/presentation/bloc/messages_badge_cubit.dart';
import '../features/moderation/data/moderation_admin_repository.dart';
import '../features/moderation/data/moderation_repository.dart';
import '../features/notifications/data/message_preview_setting.dart';
import '../features/notifications/data/hidden_actors.dart';
import '../features/notifications/data/notifications_repository.dart';
import '../features/notifications/data/push_messaging.dart' show PushMessage;
import '../features/notifications/data/push_opt_in_store.dart';
import '../features/notifications/domain/notifications_feature_flag.dart';
import '../features/notifications/presentation/bloc/push_cubit.dart';
import 'notification_actions_wiring.dart';
import '../features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import '../features/notifications/presentation/bloc/social_previews_cubit.dart';
import '../features/notifications/presentation/bloc/unread_badge_cubit.dart';
import '../features/onboarding/data/identity_repository.dart';
import '../features/onboarding/presentation/bloc/onboarding_event.dart';
import '../features/profile/presentation/bloc/user_summary_cubit.dart';
import '../features/settings/data/device_storage_usage.dart';
import '../features/settings/data/own_privacy_store.dart';
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../features/onboarding/presentation/bloc/onboarding_state.dart';
import '../features/media/data/upload/media_uploader.dart';
import '../features/media/presentation/bloc/attachments_cubit.dart';
import '../features/posts/data/drafts_repository.dart';
import '../features/posts/data/unsent_posts_store.dart';
import '../features/engagement/data/post_history_repository.dart';
import '../features/posts/data/posts_repository.dart';
import '../features/posts/domain/posts_feature_flag.dart';
import '../features/posts/presentation/drafts/pending_posts_cubit.dart';
import '../features/posts/presentation/composer/post_sender.dart';
import '../features/posts/presentation/composer/reply_sender.dart';
import '../features/timeline/data/timeline_repository.dart';
import '../features/timeline/domain/feed_key.dart';
import '../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../gen/dzeroth/messaging/v1/messaging.pbenum.dart' show Folder;
import 'session_wiring.dart';

part 'session_listeners.dart';

/// Root widget: theme + `go_router`. All dependency wiring happens in
/// `bootstrap.dart`; this widget only assembles what it's given.
class AppWidget extends StatefulWidget {
  const AppWidget({
    super.key,
    this.publicIdTransition,
    required this.authBloc,
    required this.onboardingBloc,
    required this.identityRepository,
    required this.graphRepository,
    required this.suggestionsRepository,
    required this.accountRepository,
    required this.authRepository,
    required this.database,
    this.cacheAccess,
    this.onUsableRoute,
    required this.postsRepository,
    this.articlesRepository,
    this.subscriptionRepository,
    required this.timelineRepository,
    required this.postsGate,
    required this.mediaRepository,
    this.imagePicker,
    this.recentPhotos,
    this.imageProcessor,
    this.networkTypeService,
    this.gifSource,
    this.gifPreparer,
    required this.notificationsRepository,
    required this.messagingRepository,
    required this.moderationRepository,
    this.moderationAdminRepository,
    required this.engagementRepository,
    this.impressionTracker,
    required this.bookmarksRepository,
    this.searchRepository,
    this.rankingsRepository,
    this.storiesRepository,
    this.exploreFeedRepository,
    this.pollRepository,
    required this.likesRepository,
    this.listsRepository,
    this.homeTabsRepository,
    this.communitiesRepository,
    this.beaconsRepository,
    this.creatorInsightsRepository,
    this.locationRepository,
    required this.pushCubit,
    this.telemetryConsent,
    required this.unreadBadgeCubit,
    this.servicePausedCubit,
    this.ownPrivacyStore,
    this.shareLinks,
    this.usage = const UsageReporter.none(),
    this.telemetryForget = const TelemetryDeviceForget.none(),
    this.vaultSession,
    this.encryptionDevice,
    this.messagePreviews,
    this.encryptedMessaging,
    this.groupChats,
    this.chatMedia,
    this.messageHistory,
    this.messageBackup,
    this.e2eeFlagApplied,
    this.flagsRefresh,
  });

  /// The app's one [ResumeFlagsRefresh] (bootstrap's), provided so a shown
  /// encryption claim can keep `GetMe` fresh (Plan 6 PR 6-6 fix round 1).
  /// Null in tests that do not need it: the claim then only shows.
  final ResumeFlagsRefresh? flagsRefresh;

  /// Ticks after the vault session applied an `e2ee_dm` answer (the flag
  /// wiring's completion): the status re-reads the session's plain getters
  /// then, not when the answer arrives (fix round F).
  final Listenable? e2eeFlagApplied;

  /// Plan 5b Task 14: the vault session (the reset screen reads it), the
  /// read-only device facts, and the encrypted messaging port. All null in
  /// tests that do not need them and on a platform with no vault (the port);
  /// with none of them no encryption widget is built and no call is made, so
  /// the access is `hidden` and the app is today's app.
  final VaultSession? vaultSession;
  final EncryptionDevice? encryptionDevice;

  /// "Show message text" in notifications (Android); null elsewhere in tests.
  final MessagePreviewSetting? messagePreviews;
  final EncryptedMessaging? encryptedMessaging;

  /// Group chats (flag `groups`); null in tests that never open them.
  final GroupChats? groupChats;

  /// Encrypted chat images (flag `chat_media`); null where the vault is not
  /// supported.
  final ChatMedia? chatMedia;

  /// Where encrypted messages can be kept.
  final MessageHistory? messageHistory;
  final MessageBackup? messageBackup;

  final AuthBloc authBloc;
  final OnboardingBloc onboardingBloc;
  final IdentityRepository identityRepository;
  final GraphRepository graphRepository;

  /// The 48 h "Who to follow" list behind the
  /// Home card and the desktop right column.
  final SuggestionsRepository suggestionsRepository;
  final AccountRepository accountRepository;
  final AuthRepository authRepository;
  final AppDatabase database;
  final SessionCacheAccess? cacheAccess;
  final VoidCallback? onUsableRoute;
  final PostsRepository postsRepository;
  final ArticlesRepository? articlesRepository;
  final SubscriptionRepository? subscriptionRepository;
  final TimelineRepository timelineRepository;
  final PostsFeatureGate postsGate;
  final NotificationsRepository notificationsRepository;

  /// Direct messages: the inbox and the screens after it.
  final MessagingRepository messagingRepository;
  final ModerationRepository moderationRepository;

  /// The moderator console's client; null in test harnesses (no console).
  final ModerationAdminRepository? moderationAdminRepository;

  /// Likes, reposts and quotes (`FEATURE_ENGAGEMENT`).
  final EngagementRepository engagementRepository;

  /// Collects the posts the viewer saw (`post_views`); null (tests) tracks
  /// nothing.
  final ImpressionTracker? impressionTracker;

  /// Bookmarks (`FEATURE_BOOKMARKS`): the session overlay and
  /// Add / RemoveBookmark.
  final BookmarksRepository bookmarksRepository;

  /// Search (`FEATURE_SEARCH`); null in tests that do not search.
  final SearchRepository? searchRepository;
  final RankingsRepository? rankingsRepository;

  /// Full Story (`full_story`); null in tests that do not show stories.
  final StoriesRepository? storiesRepository;

  /// The Explore grid's feed; null in tests and shells that do not show it.
  final ExploreFeedRepository? exploreFeedRepository;

  /// Poll votes: `VotePoll` behind the `engagement` flag;
  /// null in tests that do not vote (cards then show polls read-only).
  final PollRepository? pollRepository;

  /// The Likes tab of History (`FEATURE_LIKES_LIST`): `ListLikedPosts`
  /// in session memory; sign-out forgets it.
  final LikesRepository likesRepository;

  /// Lists: the only `ListService` caller and the pinned
  /// Home tabs (`GetMe.home_tabs`, `SetHomeTabs`). Null in tests that do not
  /// need them; screens arrive later.
  final ListsRepository? listsRepository;
  final HomeTabsRepository? homeTabsRepository;

  /// Communities: the only `CommunityService` caller. Null in
  /// tests that do not need it; screens arrive later onwards.
  final CommunitiesRepository? communitiesRepository;

  /// Plans (beacons): the only `BeaconService` caller. Null in tests that do
  /// not need it.
  final BeaconsRepository? beaconsRepository;
  final CreatorInsightsRepository? creatorInsightsRepository;
  final LocationRepository? locationRepository;

  /// Push registration and tap handling; built in bootstrap so the
  /// sign-out hook can unregister the device before the token is dropped.
  final PushCubit pushCubit;

  /// The telemetry consent answers; null hides the card and the rows.
  final TelemetryConsentStore? telemetryConsent;

  /// The unread badge, seeded from `GetMe`.
  final UnreadBadgeCubit unreadBadgeCubit;

  /// Drives the full-screen "service paused" state; bootstrap
  /// shares it with the API client. Null (tests) means never paused.
  final ServicePausedCubit? servicePausedCubit;

  /// The caller's read receipts and DM policy as the server last answered
  /// (F3, F9). Bootstrap creates it and feeds it every GetMe before the first
  /// one can run; null (tests) makes one fed from `initState` on.
  final OwnPrivacyStore? ownPrivacyStore;

  /// Wipes the id-bearing caches when `public_ids` flips (null in tests).
  final PublicIdTransition? publicIdTransition;

  /// The share origin and native share sheet for the post Share action,
  /// from `AppConfig.shareOrigin`. Null (tests) means no Share action.
  final ShareLinks? shareLinks;

  /// Reports usage events and screen views; drops everything while
  /// collection is off. Defaults to none (tests).
  final UsageReporter usage;

  /// Forgets this device's telemetry for a deleted account.
  final TelemetryDeviceForget telemetryForget;

  /// media (`FEATURE_MEDIA`): CreateUpload / PUT / FinalizeUpload.
  final MediaRepository mediaRepository;

  /// Photo picker and on-device resize/compress; injectable for tests.
  /// Defaults to the platform picker.
  final ImagePickerService? imagePicker;

  /// The composer's recent photos (tests); the platform's by default.
  final RecentPhotosSource? recentPhotos;

  ///
  /// [imageProcessor] defaults to [createPlatformImageProcessor] (on the web,
  /// a Web Worker, so the UI keeps running while photos are prepared).
  final ImageProcessor? imageProcessor;

  /// The connection type for Data usage; defaults to the connectivity plugin.
  final NetworkTypeService? networkTypeService;

  /// Where the composer's GIF comes from; defaults to the device
  /// gallery. [gifPreparer] checks it and makes its still thumbnail.
  final GifSource? gifSource;
  final GifPreparer? gifPreparer;

  @override
  State<AppWidget> createState() => _AppWidgetState();
}

class _AppWidgetState extends State<AppWidget> with WidgetsBindingObserver {
  late final SubscriptionCubit? _subscription =
      widget.subscriptionRepository == null
      ? null
      : SubscriptionCubit(
          repository: widget.subscriptionRepository!,
          sessionEpoch: widget.database.sessionEpoch,
        );
  // Optimistic posts live for the session only; sign-out drops them.
  final PendingPostsCubit _pendingPosts = PendingPostsCubit();
  // Sends posts after the composer closed (uploads + CreatePost); sign-out
  // stops and forgets them.
  late final PostSender _postSender = PostSender(
    pending: _pendingPosts,
    repository: widget.postsRepository,
    drafts: _drafts,
    sessionEpoch: widget.database.sessionEpoch,
    usage: widget.usage,
    onUnexpectedError: reportUnexpectedError,
    // The Undo send window (Settings); none while the setting is off.
    undoDelay: () => _undoSend.window,
    // Posts wait for a connection and send in order; what could not be sent
    // survives a restart as "Not sent" rows (never sent by itself).
    network: _networkType,
    unsent: _unsent,
    newAttachments: () => AttachmentsCubit(
      picker: _imagePicker,
      processor: _imageProcessor,
      uploader: MediaUploader(
        repository: widget.mediaRepository,
        onUnexpectedError: reportUnexpectedError,
      ),
    ),
  );
  // Sends replies with photos or a video after their composer closed (the
  // reply page does not wait for the upload); sign-out stops and forgets them.
  late final ReplySender _replySender = ReplySender(
    repository: widget.postsRepository,
    sessionEpoch: widget.database.sessionEpoch,
    usage: widget.usage,
    onUnexpectedError: reportUnexpectedError,
  );

  /// The background reply's snackbars: "Sending", then "Sent" with View, or
  /// the failure with Retry.
  void _onReplyChange(PendingReply reply) {
    final messenger = _messengerKey.currentState;
    if (messenger == null) return;
    final SnackBar bar;
    switch (reply.status) {
      case PendingReplyStatus.sending:
        bar = SnackBar(
          content: Text(
            reply.video
                ? 'Sending your reply. The video is uploading…'
                : 'Sending your reply…',
          ),
          duration: const Duration(seconds: 3),
        );
      case PendingReplyStatus.sent:
        final id = reply.created?.post.postId ?? '';
        bar = SnackBar(
          content: const Text('Your reply was sent.'),
          action: id.isEmpty
              ? null
              : SnackBarAction(
                  label: 'View',
                  onPressed: () =>
                      _appRouter.router.push(AppRouter.postPath(id)),
                ),
        );
      case PendingReplyStatus.failed:
        bar = SnackBar(
          content: Text('Reply not sent. ${reply.error ?? ''}'.trim()),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => _replySender.retry(reply.localId),
          ),
        );
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(bar);
  }

  // Processed photo bytes of unsent posts, device only (schema v15).
  late final UnsentPostsStore _unsent = UnsentPostsStore(widget.database);
  // The session's like/repost overlay; sign-out forgets it.
  late final EngagementCubit _engagement = EngagementCubit(
    repository: widget.engagementRepository,
    onUnexpectedError: reportUnexpectedError,
  );
  // The session's poll overlay: optimistic vote, fresh counts; sign-out
  // forgets it. Null without a repository (tests).
  late final PollCubit? _polls = widget.pollRepository == null
      ? null
      : PollCubit(
          repository: widget.pollRepository!,
          onUnexpectedError: reportUnexpectedError,
        );
  // The session's bookmark overlay; sign-out forgets it. The toast's
  // "View" opens the Bookmarks screen.
  late final BookmarksCubit _bookmarks = BookmarksCubit(
    repository: widget.bookmarksRepository,
    viewRoute: AppRouter.bookmarksPath,
  );
  // Session-wide live identity overlay (avatars, display names, handles)
  // applied onto frozen AuthorSnapshots across feeds, notifications, and DMs.
  final UserSummaryCubit _userSummaries = UserSummaryCubit();
  // The session's "Who to follow" rows: one list for the Home card and
  // the desktop right column; sign-out forgets it.
  late final SuggestionsCubit _suggestions = SuggestionsCubit(
    repository: widget.suggestionsRepository,
  );
  // The session's trends list: one app-level cubit, one
  // GetTrends per 5 minutes for Explore and the side column; null without a
  // search repository (tests). Sign-out forgets it.
  late final TrendsCubit? _trends = widget.searchRepository == null
      ? null
      : TrendsCubit(repository: widget.searchRepository!);
  late final RankingsCubit? _rankings = widget.rankingsRepository == null
      ? null
      : RankingsCubit(
          repository: widget.rankingsRepository!,
          store: DatabaseRankingsBoardStore(widget.database),
          uid: () => widget.authBloc.state.user?.uid,
        );
  // The `/plans` list and its "Your plans" section, shared by the band A
  // list and the band B list pane. Its cubits are
  // created on first read only (never at app start, never with `beacons`
  // off); the account reset and the flag changes below drop or rebuild
  // them. Null without a beacons repository (tests).
  late final PlansSession? _plans = widget.beaconsRepository == null
      ? null
      : PlansSession(
          repository: widget.beaconsRepository!,
          communities: widget.communitiesRepository,
          location: widget.locationRepository,
          relationshipChanges: relationshipChangesOf(widget.graphRepository),
        );
  // The desktop side column's "Happening nearby" count: one Nearby call per
  // 5 minutes, only once a card asks. Null without both repositories (tests).
  late final HappeningNearbySession? _happening =
      widget.beaconsRepository == null || widget.locationRepository == null
      ? null
      : HappeningNearbySession(
          beacons: widget.beaconsRepository!,
          location: widget.locationRepository!,
        );
  // The inbox and the Requests folder, shared by the `/messages` route, the
  // band B list pane and the Messages split page. Created on first read only,
  // while Messages is available; the account reset and access turning `hidden`
  // drop them.
  final HomeRetapSignal _homeRetap = HomeRetapSignal();
  final ExploreRetapSignal _exploreRetap = ExploreRetapSignal();

  late final ConversationsSession _conversations = ConversationsSession(
    repository: widget.messagingRepository,
    onUnexpectedError: reportUnexpectedError,
    // A first Inbox page loaded: the Messages badge re-syncs from its rows
    // (0 extra reads, D10).
    onInboxSynced: (rows, {required hasMore}) =>
        _messagesBadge.resync(rows, hasMore: hasMore),
    // Plan 5b Task 14: local previews from the port, built as the screen's
    // own `_previewSource` builds them. Without a device the check is absent
    // and a missing check means "not allowed" (the cubit fails closed).
    encrypted: widget.encryptedMessaging,
    previewsAllowed: widget.encryptionDevice == null ? null : _previewsAllowed,
  );

  /// The encryption access of this device lets the lists show local previews
  /// (`full` or `manage`) AND the vault is `ready` (fix round C, security
  /// M2: previews are decrypted text, they follow the vault: a key lost, a
  /// vault held elsewhere or unavailable shows none, whatever the flag says).
  /// Closed over objects, never a `BuildContext`.
  bool _previewsAllowed() {
    final device = widget.encryptionDevice;
    if (device == null) return false;
    if (device.vaultStatus.value != VaultStatus.ready) return false;
    final access = encryptionAccessOf(
      flagOn: widget.onboardingBloc.state.enabledFeatures.contains(
        kFeatureE2eeDm,
      ),
      vaultKnown: device.vaultKnown,
      status: device.vaultStatus.value,
    );
    return access == EncryptionAccess.full || access == EncryptionAccess.manage;
  }

  // One status for every screen (the inbox and the thread read it once in
  // build, so it exists from the first frame, above the router). Only with a
  // device. `onUnexpectedError` is passed: without it a failed `retryOpen`
  // would be swallowed.
  late final EncryptionStatusCubit? _encryptionStatus =
      widget.encryptionDevice == null
      ? null
      : EncryptionStatusCubit(
          device: widget.encryptionDevice!,
          messaging: widget.encryptedMessaging,
          flagOn: _e2eeFlagOn,
          onUnexpectedError: reportUnexpectedError,
        );

  // The in-flight vault reset lives above the route, so leaving the screen
  // mid-run neither loses the outcome nor shows a false failure on return.
  // Only with a vault session; the holder is where `resetByUser` is
  // referenced (the vault guard names that one file).
  late final ResetEncryptionHolder? _resetHolder = widget.vaultSession == null
      ? null
      : ResetEncryptionHolder(
          session: widget.vaultSession!,
          onUnexpectedError: reportUnexpectedError,
        );

  bool _e2eeFlagOn() =>
      widget.onboardingBloc.state.enabledFeatures.contains(kFeatureE2eeDm);
  Set<String>? _lastEnabledFeatures;

  /// The flag set may have changed (the status reads the flag, `mayStart`
  /// and `vaultKnown` as plain getters) and the access with it: refresh the
  /// status, and when previews are no longer allowed drop what the hoisted
  /// inbox holds, also while it is off screen.
  void _encryptionAccessMayHaveChanged() {
    _encryptionStatus?.refresh();
    if (widget.encryptionDevice != null && !_previewsAllowed()) {
      _conversations.encryptionAccessLost();
    }
  }

  /// Any change of the enabled features re-reads the access (not only the
  /// `e2ee_dm` bit: `dm_share_check` and the others are read live too).
  void _onE2eeFlagStream(OnboardingState state) {
    final features = state.enabledFeatures;
    final last = _lastEnabledFeatures;
    if (last != null &&
        last.length == features.length &&
        last.containsAll(features)) {
      return;
    }
    _lastEnabledFeatures = {...features};
    _encryptionAccessMayHaveChanged();
  }

  /// The status's own listener covers a vault status change (it refreshes);
  /// this only drops previews the vault no longer backs, also off screen.
  void _onVaultStatus() {
    if (widget.encryptionDevice != null && !_previewsAllowed()) {
      _conversations.encryptionAccessLost();
    }
  }

  // The "Turn on notifications" card's memory: one "Not now" per
  // account for Home and Notifications; keyed by the signed-in uid.
  // The store is also provided to the tree: Delete account forgets the
  // Unsent posts on this device; Delete account wipes the deleted uid's.
  late final DraftsRepository _drafts = DraftsRepository(widget.database);
  late final PostHistoryRepository _postHistory = PostHistoryRepository(
    widget.database,
  );
  // deleted uid's record there (L-6).
  late final PushOptInStore _pushOptInStore = DatabasePushOptInStore(
    widget.database,
  );
  // The consent card and Settings switches; null in tests that do not
  // exercise telemetry (then no card and no rows).
  late final TelemetryConsentCubit? _telemetryConsentCubit =
      widget.telemetryConsent == null
      ? null
      : TelemetryConsentCubit(store: widget.telemetryConsent!);
  late final PushOptInCubit _pushOptIn = PushOptInCubit(
    store: _pushOptInStore,
    push: widget.pushCubit,
  );
  // The Messages badge: conversations with unread messages, seeded
  // from `GetMe`; its own cubit, a message push never moves the notifications
  // badge. Sign-out resets it.
  final MessagesBadgeCubit _messagesBadge = MessagesBadgeCubit();
  // Blocked/muted people whose loaded notifications hide at once; cleared
  // with the notifications session (sign-out, account switch).
  final NotificationHiddenActors _hiddenActors = NotificationHiddenActors();
  late final ServicePausedCubit _servicePaused =
      widget.servicePausedCubit ?? ServicePausedCubit();
  // The one messenger of the app: sign-out clears its snackbars, so an Undo or
  // Retry of the previous account never lives into the next session
  // (L-5).
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  // The appearance choice (System / Light / Dark), saved on the device.
  late final ThemeModeCubit _themeMode = ThemeModeCubit(
    DatabaseThemeModeStore(widget.database),
  );
  // The in-app text size (F7, 100 / 115 / 130 % of the system scale),
  // saved on the device like the appearance.
  late final TextSizeCubit _textSize = TextSizeCubit(
    DatabaseTextSizeStore(widget.database),
  );
  // Data saver and the image quality choices (device level, like the text
  // size), with the connection type.
  late final NetworkTypeService _networkType =
      widget.networkTypeService ?? ConnectivityNetworkTypeService();
  // Undo send (device level, on by default).
  late final UndoSendCubit _undoSend = UndoSendCubit(
    DatabaseDataUsageStore(widget.database),
  );
  // Social activity previews (device level, on by default; E2EE DMs always
  // remain strictly private).
  late final SocialPreviewsCubit _socialPreviews = SocialPreviewsCubit(
    DatabaseSocialPreviewsStore(widget.database),
  );
  late final DataUsageCubit _dataUsage = DataUsageCubit(
    DatabaseDataUsageStore(widget.database),
    _networkType,
    deviceStorage: DeviceStorageUsage(widget.database.cachedMessageBytes),
  );
  // The caller's read receipts and DM policy as the server last answered
  // (F3, F9): fed by every GetMe, reset with the account session.
  late final OwnPrivacyStore _ownPrivacy =
      widget.ownPrivacyStore ?? OwnPrivacyStore();
  late final ImagePickerService _imagePicker =
      widget.imagePicker ?? PlatformImagePickerService();
  // The composer's camera tile and recent-photos strip: phones only.
  late final CameraPhotoService? _camera = switch (_imagePicker) {
    final CameraPhotoService camera when _phonePlatform => camera,
    _ => null,
  };
  static bool get _phonePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  late final RecentPhotosSource? _recentPhotos =
      widget.recentPhotos ?? createRecentPhotosSource();
  // Post photos are sized when processed: standard when high-quality uploads
  // are not allowed on the current connection (Settings > Data usage).
  late final ImageProcessor _imageProcessor = QualityAwareImageProcessor(
    widget.imageProcessor ?? createPlatformImageProcessor(),
    () => _dataUsage.state.uploadQuality,
  );
  late final GifSource _gifSource = widget.gifSource ?? DeviceGifSource();
  late final GifPreparer _gifPreparer =
      widget.gifPreparer ?? createPlatformGifPreparer();
  // Recent searches: this device only, wiped on sign-out.
  late final RecentSearchesStore _recentSearches = DatabaseRecentSearchesStore(
    widget.database,
  );
  // Unsaved article edits: this device only, wiped on sign-out.
  late final ArticleLocalDrafts _articleLocalDrafts =
      DatabaseArticleLocalDrafts(widget.database);

  /// A `public_ids` flip wiped the caches: the next profile carries the new
  /// user id for the viewer's own unsent posts.
  bool _restampAuthor = false;
  Set<String>? _lastFeatures;

  /// The user the Messages access probe last ran for.
  String? _probedUid;
  int _lastUnread = 0;
  DateTime? _lastResumeRefresh;
  int _lastUnreadConversations = 0;

  /// The uid whose session is on screen, to tell a switch from a refresh.
  String? _accountUid;
  int _accountGeneration = 0;

  /// Every per-account in-memory holder, reset together (see
  /// [AccountSessionReset] for the inventory).
  final AccountSessionReset _accountReset = AccountSessionReset();

  void _registerAccountState() {
    if (_subscription case final subscription?) {
      _accountReset.register(
        'subscriptions',
        () => unawaited(subscription.setAccount(null)),
      );
    }
    _accountReset
      ..register(
        'snackbars',
        () => _messengerKey.currentState?.clearSnackBars(),
      )
      ..register('post sender', _postSender.reset)
      ..register('reply sender', _replySender.reset)
      ..register('pending posts', _pendingPosts.clear)
      ..register('engagement', () {
        _engagement.reset();
        widget.engagementRepository.clearShareSession();
        widget.impressionTracker?.reset();
      })
      ..register('polls', () => _polls?.reset())
      ..register('bookmarks', _bookmarks.reset, idBearing: true)
      ..register('user summaries', _userSummaries.reset, idBearing: true)
      ..register('suggestions', _suggestions.reset, idBearing: true)
      ..register('trends', () => _trends?.reset())
      ..register('rankings', () => _rankings?.reset(), idBearing: true)
      ..register('graph', widget.graphRepository.clearCache, idBearing: true)
      ..register('likes', widget.likesRepository.clearSession, idBearing: true)
      ..register('posts', () => widget.postsRepository.clearSession())
      // What the server refused for the previous account (audit P3-13).
      ..register('identity', () => widget.identityRepository.clearSession())
      ..register('search', () => widget.searchRepository?.clearSession())
      // The Explore grid's served posts, its viral pool (posts of other
      // users) and the sources switched off for the previous account.
      ..register(
        'explore feed',
        () => widget.exploreFeedRepository?.clearSession(),
        idBearing: true,
      )
      ..register('home tabs', () => widget.homeTabsRepository?.clearSession())
      ..register(
        'lists',
        () => widget.listsRepository?.clearSession(),
        idBearing: true,
      )
      ..register('plans', () => _plans?.reset(), idBearing: true)
      ..register('happening nearby', () => _happening?.reset(), idBearing: true)
      ..register('conversations', _conversations.reset, idBearing: true)
      ..register('message privacy', _ownPrivacy.clear, idBearing: true)
      ..register('badges', () {
        widget.unreadBadgeCubit.seed(0);
        _messagesBadge.seed(0);
        _lastFeatures = null;
        _probedUid = null;
        _lastUnread = 0;
        _lastUnreadConversations = 0;
      })
      ..register('push', () {
        _foregroundMessageBanner.value = null;
        unawaited(widget.pushCubit.stop());
      })
      // Encryption (fix round D): what the previous account's session left in
      // memory, so the next one starts clean. The device's "unavailable for
      // long", the reset run's unseen outcome and the status's dismissals.
      ..register(
        'encryption device',
        () => widget.encryptionDevice?.resetForAccount(),
      )
      ..register('encryption reset run', () => _resetHolder?.reset())
      ..register('video dock', _videoDock.close)
      ..register(
        'encryption status',
        () => _encryptionStatus?.resetDismissals(),
      );
  }

  /// Sign-out or a switch of account: forget the previous account.
  void _endAccountSession() =>
      _accountReset.run(onError: reportUnexpectedError);

  /// `public_ids` flipped for the signed-in account and the id-bearing caches
  /// were wiped (`PublicIdTransition`): the hoisted state that holds ids of
  /// other users is dropped too, and a screen that was already open (it holds
  /// ids of the old kind, e.g. `/u/<old id>`) is left for Home, which loads
  /// afresh. The first `GetMe` of a session (the cached profile is showing,
  /// [OnboardingState.flagsPending]: nothing is open yet beyond what launch or
  /// a link opened) keeps the location.
  void _onPublicIdsFlipped() {
    _restampAuthor = true;
    _accountReset.runIdBearing(onError: reportUnexpectedError);
    final session = widget.onboardingBloc.state;
    final here = _appRouter.router.routeInformationProvider.value.uri.path;
    // Someone who is writing keeps their place (and their text).
    if (session.status == OnboardingStatus.ready &&
        !session.flagsPending &&
        !AppRouter.isComposerPath(here)) {
      _appRouter.router.go(AppRouter.homePath);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listeners.listen(_servicePaused.stream, _onPauseChanged);
    _videoDock.setSuspended(_servicePaused.state != ServicePauseStatus.running);
    _accountUid = widget.authBloc.state.user?.uid;
    _registerAccountState();
    _listeners.listen(_replySender.changes, _onReplyChange);
    // The create-plan form's remembered choices live in the account-scoped
    // settings; a sign-out or an account switch ends the epoch and forgets
    // them in memory too.
    PlanFormMemory.session.bind(DatabasePlanFormStore(widget.database));
    _listeners.listen(
      widget.database.sessionEpoch.ended,
      (_) => PlanFormMemory.session.forget(),
    );
    unawaited(_themeMode.load());
    unawaited(_textSize.load());
    unawaited(_dataUsage.load());
    unawaited(_undoSend.load());
    unawaited(_socialPreviews.load());
    if (widget.ownPrivacyStore == null) {
      feedOwnPrivacyStore(
        _ownPrivacy,
        identityRepository: widget.identityRepository,
        database: widget.database,
        isLive: () => mounted,
      );
    }
    _attachSessionListeners();
  }

  /// Messages became unavailable (`hidden`): the hoisted folders go. A
  /// read-only caller keeps them (the list still works).
  void _onMessagingAccess() =>
      _conversations.accessChanged(widget.messagingRepository.gate.access);

  // Observe frames already requested by the router and session. Do not
  // schedule extra frames while waiting for the first usable destination.
  void _checkFirstRoute(Duration _) {
    if (!mounted) return;
    final status = widget.authBloc.state.status;
    final profile = widget.onboardingBloc.state.status;
    final location = _appRouter.router.routerDelegate.currentConfiguration.uri;
    if (_cacheReady &&
        location.path.isNotEmpty &&
        location.path != '/' &&
        status != AuthStatus.unknown &&
        (status != AuthStatus.authenticated ||
            (profile != OnboardingStatus.unknown &&
                profile != OnboardingStatus.loading))) {
      widget.onUsableRoute?.call();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(_checkFirstRoute);
  }

  bool get _cacheReady {
    final uid = _accountUid;
    return uid == null || (widget.cacheAccess?.allows(uid) ?? true);
  }

  void _cacheAccessChanged() {
    setState(() {});
    if (_cacheReady && _accountUid != null) _loadAccountCache();
  }

  void _loadAccountCache() {
    // Clear old preferences while waiting. No account-scoped lookup until
    // the bridge has committed the new stamp, including on a manual retry.
    final uid = _cacheReady ? _accountUid : null;
    unawaited(_pushOptIn.load(uid));
    unawaited(_telemetryConsentCubit?.load(uid));
    if (_purgedDraftsUid == uid) return;
    _purgedDraftsUid = uid;
    if (uid != null) {
      _purgeExpiredDrafts(uid);
      unawaited(_postSender.restore(uid));
    }
  }

  /// The user whose expired drafts were last purged.
  String? _purgedDraftsUid;

  /// Removes [uid]'s drafts more than 30 days past their last edit, on app
  /// start and after sign-in. Local, 0 RPCs, whatever the `drafts` flag says;
  /// only that uid's rows. A failure is not worth a message: the reads filter
  /// expired rows anyway.
  void _purgeExpiredDrafts(String? uid) {
    if (uid == null || uid.isEmpty) return;
    unawaited(_drafts.purgeExpired(uid).then<void>((_) {}, onError: (_) {}));
  }

  /// A push arrived in the foreground: bump the badge, unless the list is
  /// open (it refreshes and marks everything seen itself, so the badge would
  /// only flash and then stick).
  /// Opens a tapped notification's location: nothing when it is already the
  /// current route (no duplicate stack), else pushed over the current route, so
  /// Back returns to where the user was (Home on a cold start).
  void _openPushLocation(String location) {
    final current = _appRouter.router.routeInformationProvider.value.uri;
    if (current.toString() == location || current.path == location) return;
    _appRouter.router.push(location);
  }

  void _onForegroundPush() {
    final path = _appRouter.router.routeInformationProvider.value.uri.path;
    if (path == AppRouter.notificationsPath) return;
    widget.unreadBadgeCubit.increment();
  }

  /// Shows a tappable in-app activity banner for foreground social pushes
  /// unless the user is already viewing Notifications or that exact target.
  /// Reads only local `_userSummaries` cache (0 extra RPCs). Respects the
  /// device-level [_socialPreviews] privacy toggle.
  void _onSocialPush(PushMessage message) {
    final path = _appRouter.router.routeInformationProvider.value.uri.path;
    final route = message.location ?? AppRouter.notificationsPath;
    if (path == AppRouter.notificationsPath || path == route) return;
    final showPreviews = _socialPreviews.state;
    final (String title, String subtitle, IconData icon) = showPreviews
        ? _describeSocialPush(message)
        : ('New notification', 'Tap to view', Icons.notifications_none_rounded);
    _foregroundMessageBanner.value = ForegroundMessageAlert(
      id: ++_foregroundBannerSeq,
      title: title,
      subtitle: subtitle,
      route: route,
      icon: icon,
    );
  }

  (String, String, IconData) _describeSocialPush(PushMessage message) {
    final actor = _userSummaries.state[message.actorId];
    final actorName = actor != null && actor.displayName.trim().isNotEmpty
        ? actor.displayName.trim()
        : (actor != null && actor.handle.isNotEmpty ? '@${actor.handle}' : '');
    final (
      String fallbackTitle,
      String action,
      IconData icon,
    ) = switch (message.type) {
      'reply' => (
        'New reply',
        'Replied to your post',
        Icons.chat_bubble_outline_rounded,
      ),
      'mention' => (
        'New mention',
        'Mentioned you in a post',
        Icons.alternate_email_rounded,
      ),
      'quote' => ('New quote', 'Quoted your post', Icons.format_quote_rounded),
      'like' => ('New like', 'Liked your post', Icons.favorite_border_rounded),
      'repost' => ('New repost', 'Reposted your post', Icons.repeat_rounded),
      'follow' => (
        'New follower',
        'Started following you',
        Icons.person_add_alt_1_outlined,
      ),
      'follow_request' => (
        'New follow request',
        'Requested to follow you',
        Icons.person_add_outlined,
      ),
      'follow_accepted' => (
        'Follow request accepted',
        'Accepted your follow request',
        Icons.check_circle_outline_rounded,
      ),
      'beacon_request' => (
        'New join request',
        'Asked to join your plan',
        Icons.event_outlined,
      ),
      'beacon_accepted' => (
        'Request accepted',
        'Accepted your plan request',
        Icons.event_available_outlined,
      ),
      'beacon_cancelled' => (
        'Plan cancelled',
        'A plan you joined was cancelled',
        Icons.event_busy_outlined,
      ),
      'beacon_updated' => (
        'Plan updated',
        'A plan you joined was updated',
        Icons.event_note_outlined,
      ),
      _ => (
        'New notification',
        'Tap to view',
        Icons.notifications_none_rounded,
      ),
    };
    return (actorName.isNotEmpty ? actorName : fallbackTitle, action, icon);
  }

  final ValueNotifier<ForegroundMessageAlert?> _foregroundMessageBanner =
      ValueNotifier<ForegroundMessageAlert?>(null);
  int _foregroundBannerSeq = 0;

  /// A direct-message push arrived in the foreground: the Messages
  /// badge counts the conversation unless that thread is open (it polls
  /// instead), a request (requests never count, D10) or one the cached Inbox
  /// row already shows unread (the seed or the last Inbox load counted it).
  /// Also shows a tappable top banner when the user is viewing another screen
  /// or another conversation. Reads the local cache only (0 extra reads).
  /// Never the notifications badge.
  Future<void> _onMessagePush(String conversationId) async {
    if (!widget.onboardingBloc.state.enabledFeatures.contains(
      kFeatureMessaging,
    )) {
      return;
    }
    final generation = _accountGeneration;
    pb.Conversation? cached;
    try {
      cached = await widget.messagingRepository.cachedConversation(
        conversationId,
      );
    } on Object {
      // No usable cache: count it, the next Inbox load or GetMe reconciles.
      cached = null;
    }
    if (!mounted || _accountGeneration != generation) return;
    if (cached != null && cached.folder == Folder.FOLDER_REQUESTS) return;
    _messagesBadge.onMessagePush(
      conversationId,
      cachedUnread: cached != null && cached.unreadCount > 0,
    );
    if (!_messagesBadge.isOpen(conversationId)) {
      final senderName = cached != null && cached.hasPeer()
          ? cached.peer.displayName
          : '';
      _foregroundMessageBanner.value = ForegroundMessageAlert(
        conversationId: conversationId,
        id: ++_foregroundBannerSeq,
        senderName: senderName,
      );
    }
  }

  void _onOnboarding(OnboardingState state) {
    if (!_cacheReady || state.status != OnboardingStatus.ready) return;
    // The profile ID can be public and can repeat across logins. Check the
    // Firebase owner captured at emission. uidOf rejects a prior login of A
    // even when A is also the current user.
    final accountUid = _accountUid;
    final profile = state.profile;
    final onboarding = widget.onboardingBloc;
    if (profile != null &&
        (accountUid == null ||
            onboarding.currentUid != accountUid ||
            onboarding.uidOf(state) != accountUid)) {
      return;
    }
    // A fresh GetMe changes the flag set or an unread count. Compared by
    // value: the state hands out a new set view on every read, so identity
    // would re-seed (and undo a local mark-seen) on any later emission.
    final last = _lastFeatures;
    final flagsChanged =
        last == null || !setEquals(last, state.enabledFeatures);
    // The one Messages access probe, at session start, for another
    // user, and when the flag set changes, never on an unread-count change.
    // It sends nothing when messaging is on for the caller or the cache is
    // empty.
    if (flagsChanged) _polls?.flagsChanged();
    // `beacons` off drops the hoisted Plans list; `communities` changing
    // rebuilds it (its audience chips are fixed at construction).
    if (flagsChanged) _plans?.featuresChanged(state.enabledFeatures);
    if (flagsChanged) {
      _happening?.featuresChanged(state.enabledFeatures, kHappeningNearbyFlags);
    }
    // `messaging` off with no read-only answer drops the hoisted folders.
    if (flagsChanged) _onMessagingAccess();
    final apiUserId = state.myUserId;
    if (profile != null && accountUid != null) {
      _userSummaries.putProfile(profile);
      // setAccount publishes its UID synchronously and the account reset
      // clears it. Cached and refreshed profiles share one billing lookup.
      final subscription = _subscription;
      if (subscription != null && subscription.state.uid != accountUid) {
        unawaited(subscription.setAccount(accountUid));
      }
    }
    // After a `public_ids` flip, the viewer's own unsent posts take the new id.
    if (_restampAuthor && apiUserId != null && accountUid != null) {
      _restampAuthor = false;
      _postSender.restampAuthor(
        accountUid,
        viewerAuthorSnapshot(state.profile),
      );
    }
    if (!state.flagsPending && (flagsChanged || apiUserId != _probedUid)) {
      _probedUid = apiUserId;
      // Below the version floor Messages shows the update prompt and no
      // conversation list may be read: no probe (0 RPCs).
      if (!needsUpdateFor(state, kFeatureMessaging)) {
        unawaited(widget.messagingRepository.probeAccess());
      }
    }
    final unreadChanged = _lastUnread != state.unreadNotificationCount;
    final conversationsChanged =
        _lastUnreadConversations != state.unreadConversationCount;
    if (!flagsChanged && !unreadChanged && !conversationsChanged) return;
    _lastFeatures = Set.of(state.enabledFeatures);
    _lastUnread = state.unreadNotificationCount;
    _lastUnreadConversations = state.unreadConversationCount;
    // Each badge is seeded when its own number (or the flag set) changed, so
    // a new conversation count never undoes a local mark-seen of the
    // notifications badge, and the other way round.
    // The Messages badge needs `messaging`, not `notifications` (push).
    if (flagsChanged || conversationsChanged) {
      _messagesBadge.seed(
        state.enabledFeatures.contains(kFeatureMessaging)
            ? state.unreadConversationCount
            : 0,
      );
    }
    if (!flagsChanged && !unreadChanged) return;
    if (state.enabledFeatures.contains(kFeatureNotifications)) {
      widget.unreadBadgeCubit.seed(state.unreadNotificationCount);
      unawaited(widget.pushCubit.start());
    } else {
      // Flag turned off mid-session: no listeners, no badge. The token is
      // kept (the same session may turn the flag back on).
      widget.unreadBadgeCubit.seed(0);
      unawaited(widget.pushCubit.stop(invalidateToken: false));
    }
  }

  final _listeners = _SessionListeners();

  @override
  void dispose() {
    _listeners.dispose();
    WidgetsBinding.instance.removeObserver(this);
    widget.impressionTracker?.dispose();
    PlanFormMemory.session.unbind();
    _screenViews.dispose();
    _appRouter.dispose();
    unawaited(_encryptionStatus?.close());
    _resetHolder?.dispose();
    unawaited(_postSender.dispose());
    unawaited(_replySender.dispose());
    _pendingPosts.close();
    _engagement.close();
    _polls?.close();
    _bookmarks.close();
    _userSummaries.close();
    _suggestions.close();
    _trends?.close();
    unawaited(_rankings?.close());
    _plans?.dispose();
    _happening?.dispose();
    _conversations.dispose();
    _hiddenActors.dispose();
    _homeRetap.dispose();
    _exploreRetap.dispose();
    _themeMode.close();
    _textSize.close();
    _dataUsage.close();
    _undoSend.close();
    _socialPreviews.close();
    _foregroundMessageBanner.dispose();
    _videoDock.dispose();
    if (widget.networkTypeService == null) _networkType.dispose();
    if (widget.ownPrivacyStore == null) _ownPrivacy.dispose();
    if (widget.servicePausedCubit == null) _servicePaused.close();
    _pushOptIn.close();
    _telemetryConsentCubit?.close();
    _messagesBadge.close();
    _subscription?.close();
    super.dispose();
  }

  ({FocusNode node, ModalRoute<dynamic> route, int generation})? _pausedFocus;

  // The router remains mounted under the recovery screen. Do not pop a
  // hidden draft when Android dispatches Back to the binding.
  @override
  Future<bool> didPopRoute() async =>
      widget.authBloc.state.isSigningOut ||
      _servicePaused.state != ServicePauseStatus.running;

  void _onPauseChanged(ServicePauseStatus status) {
    final paused = status != ServicePauseStatus.running;
    _videoDock.setSuspended(paused);
    if (status == ServicePauseStatus.checking) return;
    if (paused) {
      // A failed check returns to paused while Retry still owns focus.
      final node = FocusManager.instance.primaryFocus;
      final target = node?.context;
      if (node == null || target == null || !target.mounted) return;
      final route = ModalRoute.of(target);
      if (route == null || !route.isCurrent) return;
      _pausedFocus = (node: node, route: route, generation: _accountGeneration);
      node.unfocus();
      return;
    }
    final saved = _pausedFocus;
    _pausedFocus = null;
    if (saved == null) return;
    // ExcludeFocus must first release the subtree. A navigator can keep
    // an old field mounted even after another route or account took over.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _servicePaused.state != ServicePauseStatus.running ||
          saved.generation != _accountGeneration ||
          !saved.route.isCurrent ||
          !saved.node.canRequestFocus) {
        return;
      }
      final target = saved.node.context;
      if (target != null &&
          target.mounted &&
          ModalRoute.of(target) == saved.route &&
          TickerMode.valuesOf(target).enabled) {
        saved.node.requestFocus();
      }
    });
  }

  /// App or tab resumed: silently refresh `GetMe` (throttled to 60 s) so
  /// notification/message badges and follow-request counts stay fresh even
  /// without foreground push (e.g. web or push-denied devices).
  /// App or tab hidden (on the web `visibilitychange` arrives here as
  /// hidden / paused): send the views collected so far.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // A tapped message notification, queued notification actions and the
      // OS permission (P0-2, P1-11); no-op before push started.
      unawaited(widget.pushCubit.resume());
      final now = DateTime.now();
      final last = _lastResumeRefresh;
      final delta = last == null ? null : now.difference(last);
      if (_cacheReady &&
          _accountUid != null &&
          widget.onboardingBloc.state.status == OnboardingStatus.ready &&
          (delta == null ||
              delta.isNegative ||
              delta >= const Duration(seconds: 60))) {
        _lastResumeRefresh = now;
        widget.onboardingBloc.add(const OnboardingRefreshRequested());
      }
      return;
    }
    if (state == AppLifecycleState.inactive) {
      return;
    }
    unawaited(widget.impressionTracker?.onBackground());
  }

  late final ScreenViewTracker _screenViews;

  /// The mini-player, over every route (and picture-in-picture on Android).
  final _videoDock = VideoDock();

  late final AppRouter _appRouter = AppRouter(
    authBloc: widget.authBloc,
    onboardingBloc: widget.onboardingBloc,
    messagingGate: widget.messagingRepository.gate,
    ownPrivacy: _ownPrivacy,
  );

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: widget.identityRepository),
        RepositoryProvider.value(value: widget.graphRepository),
        RepositoryProvider.value(value: widget.accountRepository),
        RepositoryProvider.value(value: widget.authRepository),
        RepositoryProvider.value(value: widget.database),
        RepositoryProvider<NetworkTypeService>.value(value: _networkType),
        RepositoryProvider<PushOptInStore>.value(value: _pushOptInStore),
        RepositoryProvider<DraftsRepository>.value(value: _drafts),
        RepositoryProvider<UnsentPostsStore>.value(value: _unsent),
        RepositoryProvider<PostSender>.value(value: _postSender),
        RepositoryProvider<ReplySender>.value(value: _replySender),
        RepositoryProvider<PostHistoryRepository>.value(value: _postHistory),
        RepositoryProvider<UnexpectedErrorReporter>.value(
          value: reportUnexpectedError,
        ),
        RepositoryProvider.value(value: widget.postsRepository),
        if (widget.articlesRepository != null)
          RepositoryProvider<ArticlesRepository>.value(
            value: widget.articlesRepository!,
          ),
        RepositoryProvider.value(value: widget.timelineRepository),
        RepositoryProvider.value(value: widget.mediaRepository),
        RepositoryProvider<ImagePickerService>.value(value: _imagePicker),
        if (_camera != null)
          RepositoryProvider<CameraPhotoService>.value(value: _camera),
        if (_recentPhotos != null)
          RepositoryProvider<RecentPhotosSource>.value(value: _recentPhotos),
        RepositoryProvider<RecentSearchesStore>.value(value: _recentSearches),
        RepositoryProvider<ArticleLocalDrafts>.value(
          value: _articleLocalDrafts,
        ),
        RepositoryProvider<OwnPrivacyStore>.value(value: _ownPrivacy),
        RepositoryProvider<ImageProcessor>.value(value: _imageProcessor),
        RepositoryProvider<GifSource>.value(value: _gifSource),
        RepositoryProvider<GifPreparer>.value(value: _gifPreparer),
        RepositoryProvider.value(value: widget.notificationsRepository),
        RepositoryProvider.value(value: widget.messagingRepository),
        if (widget.groupChats != null)
          RepositoryProvider<GroupChats>.value(value: widget.groupChats!),
        if (widget.messageBackup case final backup?)
          RepositoryProvider<MessageBackup>.value(value: backup),
        if (widget.messageHistory case final history?)
          RepositoryProvider<MessageHistory>.value(value: history),
        if (widget.chatMedia case final media?) ...[
          RepositoryProvider<ChatImages>.value(value: media.images),
          RepositoryProvider<ChatMediaSends>.value(value: media.sends),
          RepositoryProvider<VoiceRecorder>.value(value: media.recorder),
          RepositoryProvider<VoicePlayer>.value(value: media.player),
          RepositoryProvider<ChatFilePicker>.value(value: media.filePicker),
          RepositoryProvider<ChatFileSaver>.value(value: media.fileSaver),
          RepositoryProvider<ChatVideoStage>.value(value: media.videoStage),
          RepositoryProvider<ChatVideoPicker>(
            create: (_) =>
                DeviceChatVideoPicker(processor: () => _imageProcessor),
          ),
        ],
        RepositoryProvider.value(value: widget.moderationRepository),
        if (widget.moderationAdminRepository != null)
          RepositoryProvider<ModerationAdminRepository>.value(
            value: widget.moderationAdminRepository!,
          ),
        RepositoryProvider.value(value: widget.engagementRepository),
        if (widget.impressionTracker != null)
          RepositoryProvider<ImpressionTracker>.value(
            value: widget.impressionTracker!,
          ),
        RepositoryProvider.value(value: widget.bookmarksRepository),
        if (widget.searchRepository != null)
          RepositoryProvider<SearchRepository>.value(
            value: widget.searchRepository!,
          ),
        if (widget.rankingsRepository != null)
          RepositoryProvider<RankingsRepository>.value(
            value: widget.rankingsRepository!,
          ),
        if (widget.storiesRepository != null)
          RepositoryProvider<StoriesRepository>.value(
            value: widget.storiesRepository!,
          ),
        if (widget.exploreFeedRepository != null)
          RepositoryProvider<ExploreFeedRepository>.value(
            value: widget.exploreFeedRepository!,
          ),
        RepositoryProvider.value(value: widget.likesRepository),
        if (widget.listsRepository != null)
          RepositoryProvider.value(value: widget.listsRepository!),
        if (widget.homeTabsRepository != null)
          RepositoryProvider.value(value: widget.homeTabsRepository!),
        if (widget.communitiesRepository != null)
          RepositoryProvider.value(value: widget.communitiesRepository!),
        if (widget.beaconsRepository != null)
          RepositoryProvider.value(value: widget.beaconsRepository!),
        if (widget.creatorInsightsRepository != null)
          RepositoryProvider.value(value: widget.creatorInsightsRepository!),
        if (widget.locationRepository != null)
          RepositoryProvider.value(value: widget.locationRepository!),
        if (_plans case final plans?)
          RepositoryProvider<PlansSession>.value(value: plans),
        if (_happening case final happening?)
          RepositoryProvider<HappeningNearbySession>.value(value: happening),
        RepositoryProvider<ConversationsSession>.value(value: _conversations),
        RepositoryProvider<NotificationHiddenActors>.value(
          value: _hiddenActors,
        ),
        // Plan 5b Task 14, above the router so the thread's modal search
        // sheet and the panels see them (they read them once in initState).
        // The port is provided as the NULLABLE type on purpose: every
        // screen reads `context.read<EncryptedMessaging?>()`, and null means
        // "no encrypted messaging here" (a platform with no vault, tests).
        if (widget.vaultSession case final vault?)
          RepositoryProvider<VaultSession>.value(value: vault),
        if (widget.messagePreviews case final previews?)
          RepositoryProvider<MessagePreviewSetting>.value(value: previews),
        if (widget.encryptionDevice case final device?)
          RepositoryProvider<EncryptionDevice>.value(value: device),
        RepositoryProvider<EncryptedMessaging?>.value(
          value: widget.encryptedMessaging,
        ),
        if (_resetHolder case final holder?)
          RepositoryProvider<ResetEncryptionHolder>.value(value: holder),
        if (widget.flagsRefresh case final refresh?)
          RepositoryProvider<ResumeFlagsRefresh>.value(value: refresh),
        RepositoryProvider<HomeRetapSignal>.value(value: _homeRetap),
        RepositoryProvider<ExploreRetapSignal>.value(value: _exploreRetap),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: widget.authBloc),
          if (_subscription case final subscription?)
            BlocProvider.value(value: subscription),
          BlocProvider.value(value: widget.onboardingBloc),
          BlocProvider.value(value: _pendingPosts),
          BlocProvider.value(value: _engagement),
          if (_polls case final polls?) BlocProvider.value(value: polls),
          BlocProvider.value(value: _bookmarks),
          BlocProvider.value(value: _userSummaries),
          BlocProvider.value(value: _suggestions),
          if (_trends case final trends?) BlocProvider.value(value: trends),
          BlocProvider.value(value: widget.pushCubit),
          BlocProvider.value(value: _pushOptIn),
          if (_telemetryConsentCubit case final consent?)
            BlocProvider.value(value: consent),
          BlocProvider.value(value: widget.unreadBadgeCubit),
          BlocProvider.value(value: _messagesBadge),
          BlocProvider.value(value: _themeMode),
          BlocProvider.value(value: _textSize),
          BlocProvider.value(value: _socialPreviews),
          BlocProvider.value(value: _dataUsage),
          BlocProvider.value(value: _undoSend),
          BlocProvider.value(value: _servicePaused),
          // Never a nullable type argument; read sites use
          // `context.watch<EncryptionStatusCubit?>()`.
          if (_encryptionStatus case final status?)
            BlocProvider<EncryptionStatusCubit>.value(value: status),
          if (_rankings case final rankings?)
            BlocProvider<RankingsCubit>.value(value: rankings),
        ],
        child: ShareLinksScope(
          links: widget.shareLinks,
          child: BlocBuilder<ThemeModeCubit, ThemeMode>(
            builder: (context, mode) => MaterialApp.router(
              title: 'Dzeroth',
              debugShowCheckedModeBanner: false,
              scaffoldMessengerKey: _messengerKey,
              theme: appLightTheme,
              darkTheme: appDarkTheme,
              themeMode: mode,
              routerConfig: _appRouter.router,
              builder: (context, child) {
                // Keep account routes unmounted while ownership is uncertain.
                if (!_cacheReady) {
                  return _CacheClaimView(retry: widget.cacheAccess?.retry);
                }
                final dark = Theme.of(context).brightness == Brightness.dark;
                final surface = Theme.of(context).colorScheme.surface;
                // The web theme colour and the status-bar icons follow the
                // theme (a top bar that is not an `AppBar` sets neither).
                return Title(
                  title: 'Dzeroth',
                  color: surface,
                  child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle(
                      statusBarColor: Colors.transparent,
                      statusBarIconBrightness: dark
                          ? Brightness.light
                          : Brightness.dark,
                      statusBarBrightness: dark
                          ? Brightness.dark
                          : Brightness.light,
                    ),
                    child: UsageScope(
                      reporter: widget.usage,
                      child: TelemetryForgetScope(
                        forget: widget.telemetryForget,
                        // The text size multiplies the system scale for
                        // every route, dialog and overlay below; the same
                        // tree at every size (F7).
                        child: AppTextSizeScope(
                          child: _PausedOverlay(
                            // Same tree at every width and flag state.
                            child: SigningOutOverlay(
                              child: VideoDockScope(
                                dock: _videoDock,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    TabletRouteSnackBars(
                                      // Feed videos and GIFs that play on screen.
                                      child: FeedAutoplayScope(
                                        child: child ?? const SizedBox.shrink(),
                                      ),
                                    ),
                                    ForegroundMessageBanner(
                                      alert: _foregroundMessageBanner,
                                      onOpen: (convId) => _appRouter.router
                                          .push(AppRouter.messagePath(convId)),
                                      onOpenRoute: (route) =>
                                          _appRouter.router.push(route),
                                      onDismiss: () =>
                                          _foregroundMessageBanner.value = null,
                                    ),
                                    MobileDataWarningSheet(
                                      network: _networkType,
                                      onOpenDataUsage: () => _appRouter.router
                                          .push(AppRouter.dataUsagePath),
                                    ),
                                    // Last: in picture-in-picture it is the
                                    // whole (small) window.
                                    VideoDockOverlay(
                                      onExpand: (video) =>
                                          _appRouter.router.push(
                                            AppRouter.postPhotoPath(
                                              video.postId,
                                              video.index + 1,
                                            ),
                                            extra: const <String, List<int>>{},
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CacheClaimView extends StatelessWidget {
  const _CacheClaimView({required this.retry});

  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: Semantics(
            liveRegion: true,
            child: AppEmptyView(
              centered: true,
              title: retry == null
                  ? 'Preparing your account…'
                  : 'Couldn’t open your local storage',
              subtitle: retry == null ? null : 'Check that your device has space available, then try again.',
              action: retry == null
                  ? null
                  : AppPillButton(label: 'Retry', onPressed: retry),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Shows [ServicePausedView] over the app while the API is paused.
/// The app underneath stays mounted (hidden and out of semantics), so the
/// current screen is exactly where it was when the service comes back.
class _PausedOverlay extends StatelessWidget {
  const _PausedOverlay({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServicePausedCubit, ServicePauseStatus>(
      builder: (context, status) {
        final paused = status != ServicePauseStatus.running;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: paused,
              child: ExcludeFocus(
                excluding: paused,
                child: TickerMode(enabled: !paused, child: child),
              ),
            ),
            if (paused)
              ServicePausedView(
                checking: status == ServicePauseStatus.checking,
                onRetry: () => context.read<ServicePausedCubit>().recheck(),
              ),
          ],
        );
      },
    );
  }
}
