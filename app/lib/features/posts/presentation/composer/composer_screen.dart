import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../post_subscription_policy.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/telemetry/usage_reporter.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/close_routes_above.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pbenum.dart' as beacons;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/post/card/embedded_post_card.dart';
import '../../../beacons/domain/beacons_feature_flag.dart';
import '../../../beacons/presentation/widgets/cards/post_beacon_embed.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/widgets/verify_email_view.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/domain/communities_feature_flag.dart';
import '../../../engagement/domain/engagement_feature_flag.dart';
import '../../../media/data/image/gif_source.dart';
import '../../../media/data/image/image_picker_service.dart';
import '../../../media/data/image/recent_photos_source.dart';
import '../../../media/data/upload/media_repository.dart';
import '../../../media/data/upload/media_uploader.dart';
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/media_feature_flag.dart';
import '../../../media/presentation/bloc/attachments_cubit.dart';
import '../../../media/presentation/media_error_messages.dart';
import '../../../media/presentation/widgets/attachment_grid.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/drafts_repository.dart';
import '../../data/posts_repository.dart';
import '../../domain/composer_attachment_rules.dart';
import '../../domain/composer_draft.dart';
import '../../domain/content_label.dart';
import '../../domain/post_text_rules.dart';
import '../../domain/posts_feature_flag.dart';
import '../../domain/reply_audience.dart';
import '../../domain/viewer_author_snapshot.dart';
import 'composer_cubit.dart';
import '../drafts/pending_posts_cubit.dart';
import 'post_sender.dart';
import '../../../premium/presentation/bloc/subscription_cubit.dart';
import '../../../stories/domain/stories_feature_flag.dart';
import '../../../stories/domain/story_labels.dart';
import '../../../stories/domain/story_reason.dart';
import '../../../premium/presentation/plus_upsell.dart';
import '../post_error_messages.dart';
import '../quote_gate.dart';
import 'audience_sheet.dart';
import 'composer_frame.dart';
import 'composer_media_button.dart';
import 'composer_panel.dart';
import 'composer_pill.dart';
import 'composer_tool_button.dart';
import '../../../beacons/presentation/widgets/plan_picker.dart';
import 'draft_plan.dart';
import 'composer_poll_builder.dart';
import '../drafts/draft_dialogs.dart';
import '../drafts/draft_problem_hint.dart';
import 'reply_audience_sheet.dart';
import '../scheduled/schedule_controls.dart';
import '../../../../shared/widgets/primitives/buttons/submit_shortcut.dart';
import '../scheduled/schedule_dialog.dart';
import 'send_conflict_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../../../shared/widgets/speech/speech_access.dart';

part 'composer_exit_guard.dart';
part 'composer_pills.dart';
part 'composer_recent_photos.dart';
part 'composer_widgets.dart';
part 'story_answer_fields.dart';

/// Shown when a picked draft could not be opened.
const kDraftGoneMessage = 'That draft is no longer available.';

/// The words could not be stored on this device; they stay in the composer.
const kDraftNotSavedMessage = "Couldn't save that draft. Please try again.";
const kDraftNeedsNoMediaMessage =
    'That draft has a poll. Remove your photos or GIF to open it.';

/// The server posted without the community (an older revision
/// dropped the field), so the post is open to everyone.
const kCommunityNotAddedMessage = kCommunityNotAddedText;

/// Absolute paid text bound. The current verified tier controls the counter
/// and submit rules; a huge paste never makes every keystroke expensive.
const kComposerInputCap = kMaxPaidPostCodePoints;

/// `/compose`: write a text post. 280 code points counted after NFC
///At most 10 lines; Post is disabled otherwise. The server
/// stays authoritative.
///
/// With [quoteOfPostId] (`/compose?quote=<id>`) it is the quote
/// composer: the same screen and the same 280 limit, with a preview of the
/// quoted post ([quotePreview], a frozen snapshot passed by the router; null
/// after a page reload) under the text field. It needs the `engagement` flag
/// and the `quotes` flag (see [quoteCreationAllowed]); without them it shows
/// "not available" instead of a composer that could only fail.
class ComposerScreen extends StatelessWidget {
  const ComposerScreen({
    super.key,
    this.quoteOfPostId = '',
    this.quotePreview,
    this.answer,
    this.planId = '',
    this.planPreview,
    this.draftId = '',
    this.communityId = '',
    this.edit,
    this.photo,
    @visibleForTesting this.scheduleClock,
  });

  /// A photo to open the new post with (`ComposePhotoSeed`, the photo
  /// viewer's "Post Photo"; the route passes it only for a new root post).
  /// Added while photos are offered and no edited post's photos come along;
  /// added, not picked, so the photo editor does not open by itself.
  final Uint8List? photo;

  /// A failed background post being edited (the status row's Edit): the
  /// composer opens on its text, audience, poll and community, and on its
  /// photos when they are still held. Wins over [draftId].
  final PostEditSeed? edit;

  final String quoteOfPostId;

  /// The plan the post shares (`/compose?plan=<id>`, `CreatePost.beacon_id`),
  /// or empty. Honoured only for a new root post (never with a quote) while
  /// `beacons` and `post_beacon_embed` are on for the caller; otherwise the
  /// composer opens as a plain post.
  final String planId;

  /// The plan card shown under the text ([planId]'s snapshot, passed by the
  /// router; null after a page reload: a plain line then).
  final pb.BeaconPreview? planPreview;

  /// The community to preselect as the audience (`/compose?community=<id>`),
  /// or empty. Used only while `communities` is on and the caller is
  /// in it; any other id opens on Everyone with a notice.
  final String communityId;

  /// The saved draft to continue (`/compose?draft=<id>`), or empty for
  /// a new post. Used only while `drafts` is on. A draft that is gone (or
  /// belongs to another account) opens a new post under a fresh id.
  final String draftId;
  final pb.EmbeddedPost? quotePreview;

  /// `/compose?quote=<id>&story=<reason>`: the quote is the full story of the
  /// quoted post, for that reason or one still to pick. Only with `full_story`
  /// on; otherwise an ordinary quote.
  final ({StoryQuickReason? reason})? answer;

  /// The clock the Schedule dialog reads, both for the time it opens on and
  /// for the check on Confirm (null: the device clock). A seam for tests: the
  /// check moves with the real clock, so a test that opens the dialog and
  /// presses Confirm either side of a minute boundary would be refused.
  final DateTime Function()? scheduleClock;

  @override
  Widget build(BuildContext context) {
    if (quoteOfPostId.isNotEmpty && !quoteCreationAllowed(context)) {
      return Scaffold(
        appBar: AppPageBar.close(
          title: 'Quote',
          onBack: () =>
              context.canPop() ? context.pop() : context.go(AppRouter.homePath),
        ),
        body: const SafeArea(
          child: AppErrorView(
            error: FeatureDisabledException('Quotes are not available.'),
          ),
        ),
      );
    }
    // Unsent posts: `drafts` on, a signed-in account, and a new root
    // post (a quote never has a draft). Nothing draft-related is read from
    // the tree otherwise. On the pure-Dart session cache (the web start-up
    // fallback without sqlite) a draft would be gone on reload, so drafts
    // act as off there.
    final uid =
        quoteOfPostId.isEmpty &&
            featureEnabledSnapshot(context, kFeatureDrafts) &&
            !(context.read<AppDatabase?>()?.keepsNothing ?? false)
        ? (context.read<AuthBloc>().state.user?.uid ?? '')
        : '';
    final seed = edit;
    if (seed != null && quoteOfPostId.isEmpty) {
      return _composer(
        context,
        uid: uid,
        initial: seed.toDraft(uid, DateTime.now()),
        seed: seed,
      );
    }
    if (uid.isNotEmpty && draftId.isNotEmpty) {
      return _DraftLoader(
        uid: uid,
        draftId: draftId,
        builder: (context, draft) =>
            _composer(context, uid: uid, initial: draft),
      );
    }
    return _composer(context, uid: uid);
  }

  /// Plans may be shared on posts: both flags are on.
  bool _plansOn(BuildContext context) =>
      featureEnabledSnapshot(context, kFeatureBeacons) &&
      featureEnabledSnapshot(context, kFeaturePostBeaconEmbed);

  /// The plan the route asks for. Only its id is known without the preview.
  DraftPlan? get _askedPlan => planId.isEmpty
      ? null
      : planPreview?.beaconId == planId
      ? draftPlanOf(planPreview!)
      : DraftPlan(id: planId);

  Widget _composer(
    BuildContext context, {
    required String uid,
    ComposerDraft? initial,
    PostEditSeed? seed,
  }) {
    final profile = context.read<OnboardingBloc>().state.profile;
    // The photo button exists only with FEATURE_MEDIA on (plan D3); with
    // it off nothing media-related is created or read from the tree.
    // The posts gate may already know the media sub-feature is off (a
    // FEATURE_DISABLED earlier this session): then no photo button either.
    final mediaEnabled =
        featureEnabledSnapshot(context, kFeatureMedia) &&
        context.read<PostsRepository>().subFeatureEnabled(
          kPostsSubFeatureMedia,
        );
    // The photos of an edited post come along only while photos are offered
    // and the cubit is still open; otherwise the composer opens on the text
    // and the cubit is released.
    final held = seed?.attachments;
    final reusable = mediaEnabled && held != null && !held.isClosed
        ? held
        : null;
    if (held != null && reusable == null && !held.isClosed) {
      unawaited(held.close());
    }
    // The audience picker: `communities` on and the caller not
    // protected (the server answers PROTECTED_ACCOUNT to a community post).
    final answer = featureEnabledSnapshot(context, kFeatureFullStory)
        ? this.answer
        : null;
    final communitiesOn =
        // A full story is for everyone who can see the post.
        answer == null &&
        featureEnabledSnapshot(context, kFeatureCommunities) &&
        !(profile?.isPrivate ?? false);
    return MultiBlocProvider(
      providers: [
        if (mediaEnabled)
          BlocProvider<AttachmentsCubit>(
            // Edit on a failed post brings its photos (and their uploads).
            create: (context) {
              if (reusable != null) return reusable;
              final cubit = AttachmentsCubit(
                picker: context.read<ImagePickerService>(),
                processor: context.read<ImageProcessor>(),
                uploader: MediaUploader(
                  repository: context.read<MediaRepository>(),
                  onUnexpectedError: context.read<UnexpectedErrorReporter>(),
                ),
                // Only a composer that offers GIFs needs the GIF pieces.
                gifSource: featureEnabledSnapshot(context, kFeatureGif)
                    ? context.read<GifSource>()
                    : null,
                gifPreparer: featureEnabledSnapshot(context, kFeatureGif)
                    ? context.read<GifPreparer>()
                    : null,
                gifEnabled: featureEnabledSnapshot(context, kFeatureGif),
              );
              // The seeded photo (the photo viewer's "Post Photo").
              final seeded = photo;
              if (seeded != null) unawaited(cubit.addImages([seeded]));
              return cubit;
            },
          ),
        BlocProvider<ComposerCubit>(
          create: (context) => ComposerCubit(
            communitiesEnabled: communitiesOn,
            communities: communitiesOn
                ? context.read<CommunitiesRepository>()
                : null,
            initialCommunityId: communityId,
            postsRepository: context.read<PostsRepository>(),
            postTextLimit: () => subscriptionPostLimit(context),
            postPolicyChanges: subscriptionPostChanges(context),
            pending: context.read<PendingPostsCubit>(),
            sender: context.read<PostSender?>(),
            resumeKey: seed?.key == null
                ? null
                : (
                    key: seed!.key!,
                    startedAt: seed.keyStartedAt ?? DateTime.now(),
                  ),
            author: viewerAuthorSnapshot(profile),
            quoteOfPostId: quoteOfPostId,
            answer: answer,
            plan: _plansOn(context) ? _askedPlan : null,
            planFlag: _plansOn(context),
            attachments: mediaEnabled ? context.read<AttachmentsCubit>() : null,
            // Setting an audience needs the flag; a quote is a root post, so
            // it may (a reply never uses this screen).
            replyAudienceEnabled: featureEnabledSnapshot(
              context,
              kFeatureReplyAudience,
            ),
            contentLabelsEnabled: featureEnabledSnapshot(
              context,
              kFeatureContentLabels,
            ),
            // Scheduling needs both flags; the cubit also refuses it for a
            // quote (a reply never uses this screen).
            scheduleEnabled:
                featureEnabledSnapshot(context, kFeaturePosts) &&
                featureEnabledSnapshot(context, kFeatureScheduledPosts),
            // The toolbar rules read these raw flags; the cubit adds
            // the gate's memory of a FEATURE_DISABLED (`ComposerCubit.rules`).
            pollsFlag: featureEnabledSnapshot(context, kFeaturePolls),
            engagementOn: featureEnabledSnapshot(context, kFeatureEngagement),
            gifFlag: featureEnabledSnapshot(context, kFeatureGif),
            mediaOn: mediaEnabled,
            onUnexpectedError: context.read<UnexpectedErrorReporter>(),
            drafts: uid.isEmpty ? null : context.read<DraftsRepository>(),
            uid: uid,
            initialDraft: initial,
            usage: UsageScope.of(context),
            // The session the posts repository writes under: a send that
            // outlives it (sign-out, account switch) is not sent. The app
            // always provides the database; a test tree without one gets a
            // private epoch that never ends.
            sessionEpoch: context.read<AppDatabase?>()?.sessionEpoch,
          )..loadAudiences(),
        ),
      ],
      child: mediaEnabled
          ? BlocListener<AttachmentsCubit, AttachmentsState>(
              listenWhen: (prev, curr) =>
                  (curr.pickFailed && !prev.pickFailed) ||
                  (curr.refusal != null && prev.refusal == null),
              listener: (context, state) {
                final cubit = context.read<AttachmentsCubit>();
                showAppSnack(context, state.refusal ?? kPickFailedMessage);
                if (state.refusal != null) {
                  cubit.refusalShown();
                } else {
                  cubit.pickFailureShown();
                }
              },
              child: _ComposerView(
                mediaEnabled: mediaEnabled,
                quotePreview: quotePreview,
                avatarUrl: viewerAuthorSnapshot(profile).avatarUrl,
                avatarName: profile?.displayName ?? '',
                scheduleClock: scheduleClock,
                initialText: initial?.text ?? '',
              ),
            )
          : _ComposerView(
              mediaEnabled: mediaEnabled,
              quotePreview: quotePreview,
              avatarUrl: viewerAuthorSnapshot(profile).avatarUrl,
              avatarName: profile?.displayName ?? '',
              scheduleClock: scheduleClock,
              initialText: initial?.text ?? '',
            ),
    );
  }
}

/// Reads the saved draft once, then builds the composer on it. The read is
/// local (drift): a blank frame at most. A missing draft builds with null.
class _DraftLoader extends StatefulWidget {
  const _DraftLoader({
    required this.uid,
    required this.draftId,
    required this.builder,
  });

  final String uid;
  final String draftId;
  final Widget Function(BuildContext context, ComposerDraft? draft) builder;

  @override
  State<_DraftLoader> createState() => _DraftLoaderState();
}

class _DraftLoaderState extends State<_DraftLoader> {
  late final Future<ComposerDraft?> _draft;

  @override
  void initState() {
    super.initState();
    _draft = context
        .read<DraftsRepository>()
        .read(widget.uid, widget.draftId)
        // A storage failure opens a new post rather than a dead screen.
        .then<ComposerDraft?>((d) => d, onError: (_) => null);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ComposerDraft?>(
      future: _draft,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: SizedBox.expand());
        }
        return widget.builder(context, snapshot.data);
      },
    );
  }
}

class _ComposerView extends StatefulWidget {
  const _ComposerView({
    required this.mediaEnabled,
    required this.avatarUrl,
    required this.avatarName,
    this.quotePreview,
    this.scheduleClock,
    this.initialText = '',
  });

  /// The text a continued draft starts with.
  final String initialText;

  final bool mediaEnabled;
  final pb.EmbeddedPost? quotePreview;

  /// The viewer's avatar and its initials fallback.
  final String avatarUrl;
  final String avatarName;

  /// [ComposerScreen.scheduleClock].
  final DateTime Function()? scheduleClock;

  @override
  State<_ComposerView> createState() => _ComposerViewState();
}

class _ComposerViewState extends State<_ComposerView>
    with ComposerPanelHost<_ComposerView> {
  late final _controller = TextEditingController(text: widget.initialText);
  final _questionFocus = FocusNode();

  final _questionKey = GlobalKey();

  @override
  TextEditingController get words => _controller;
  @override
  FocusNode get wordsFocus => _questionFocus;
  @override
  void wordsChanged(String text) =>
      context.read<ComposerCubit>().textChanged(text);

  @override
  void initState() {
    super.initState();
    initPanel();
  }

  @override
  void dispose() {
    _questionFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// The server turned scheduling off: the cubit has already dropped the
  /// schedule, but the error is still about scheduling.
  bool _refusedScheduling(AppException error) =>
      error is FeatureDisabledException &&
      error.feature == kFeatureScheduledPosts;

  /// A tap on Schedule is waiting for a fresh subscription status.
  bool _checkingPlus = false;

  /// The Schedule button for a Free account where Plus is on sale: the Plus
  /// dialog. Decided on a fresh status, because Plus may have been bought on
  /// another device; then the Schedule dialog opens as usual.
  Future<void> _scheduleOrUpsell(BuildContext context) async {
    if (_checkingPlus) return;
    _checkingPlus = true;
    try {
      await refreshSubscriptionNow(context);
    } finally {
      _checkingPlus = false;
    }
    if (!context.mounted || _left) return;
    final offer = subscriptionScheduleOffer(context);
    if (offer == ScheduleOffer.open) {
      await _openSchedule(context);
      return;
    }
    if (offer == ScheduleOffer.upsell) await showPlusUpsellDialog(context);
  }

  /// The server refused to schedule without Plus, so the loaded status was out
  /// of date or unknown: read it again and offer Plus where it can be bought.
  /// The post, its photos and its time stay in the composer.
  Future<void> _plusNeeded(
    BuildContext context,
    SubscriptionRequiredException error,
  ) async {
    await refreshSubscriptionNow(context);
    if (!context.mounted || _left) return;
    if (subscriptionCanUpsell(context)) {
      await showPlusUpsellDialog(context);
      return;
    }
    showAppSnack(context, scheduleErrorMessage(error));
  }

  /// SchedulePost succeeded: the cubit has reset the composer, so clear the
  /// field, and say when the post will go out (the time the server stored).
  /// The messenger is app-level; "View" opens the Scheduled list.
  void _onScheduled(BuildContext context, pb.ScheduledPost scheduled) {
    _controller.clear();
    final router = GoRouter.of(context);
    final cubit = context.read<ComposerCubit>();
    showAppSnack(
      context,
      scheduledToastText(
        scheduled,
        use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
      ),
      action: scheduledToastHasView(scheduled)
          ? SnackBarAction(
              label: 'View',
              onPressed: () => unawaited(_showScheduledList(router, cubit)),
            )
          : null,
    );
    cubit.scheduledNoticeShown();
  }

  /// Back from the Scheduled list (or a tap on a control that went stale),
  /// which may have learned that scheduling is switched off
  /// (FEATURE_DISABLED): drop a time that can no longer be sent, so "Post"
  /// means what it says, and rebuild, because `canSchedule` reads the gate
  /// and nothing in the cubit state changes when only the gate does.
  void _scheduleAvailabilityMayHaveChanged(ComposerCubit cubit) {
    if (!mounted || cubit.isClosed) return;
    cubit.scheduleAvailabilityChecked();
    setState(() {});
  }

  /// The server posted the question without its poll. Tell the
  /// user once and offer Delete (the post is a bare question) or Keep. The
  /// messenger and the repository are taken before the screen pops, so the
  /// snackbar outlives it.
  void _warnPollNotAdded(BuildContext context, pb.PostView created) =>
      _warnNotApplied(context, created, kPollNotAddedMessage);

  /// The same warning for a field the server dropped (the poll, the
  /// community): [message] and Keep / Delete.
  void _warnNotApplied(
    BuildContext context,
    pb.PostView created,
    String message,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    final posts = context.read<PostsRepository>();
    final postId = created.post.postId;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          content: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(message),
              AppPillButton(
                label: 'Keep',
                variant: AppButtonVariant.text,
                onPressed: messenger.hideCurrentSnackBar,
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'Delete',
            onPressed: () =>
                unawaited(_deleteBarePost(messenger, posts, postId)),
          ),
        ),
      );
  }

  Future<void> _deleteBarePost(
    ScaffoldMessengerState messenger,
    PostsRepository posts,
    String postId,
  ) async {
    try {
      await posts.deletePost(postId: postId, idempotencyKey: const Uuid().v4());
    } on Object {
      messenger.showAppSnack("Couldn't delete the post. Try again.");
    }
  }

  /// Pushes the Scheduled list over the composer. With unsent posts on it is
  /// the Drafts screen's Scheduled tab in pick mode, so a draft chosen from
  /// the Unsent tab comes back here and loads in place (never a second
  /// composer); otherwise the old Scheduled screen. Then re-checks that
  /// scheduling is still on.
  Future<void> _showScheduledList(GoRouter router, ComposerCubit cubit) async {
    if (cubit.draftsActive) {
      // Pick mode only while this composer is still there to receive it
      // (the toast's "View" can outlive the screen).
      final picked = await router.push<String>(
        AppRouter.scheduledTabPath,
        extra: mounted && !cubit.isClosed,
      );
      await _loadPicked(cubit, picked);
    } else {
      await router.push(AppRouter.scheduledPostsPath);
    }
    _scheduleAvailabilityMayHaveChanged(cubit);
  }

  /// The "Drafts" header button: keeps what was typed (so the list shows it),
  /// then opens the Drafts screen in pick mode. A chosen draft replaces the
  /// text, poll and audience here, under its own id.
  Future<void> _openDrafts(BuildContext context) async {
    final cubit = context.read<ComposerCubit>();
    if (cubit.state.isSubmitting) return;
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (cubit.hasUnsavedDraftChanges) {
      final result = await cubit.saveDraft();
      // A chosen draft would replace these words, and they are nowhere else.
      if (result == DraftSaveResult.failed) {
        messenger.showAppSnack(kDraftNotSavedMessage);
        return;
      }
      if (result == DraftSaveResult.savedDroppedOldest) {
        _droppedOldestNotice(messenger);
      }
    }
    if (!mounted || cubit.isClosed) return;
    final picked = await router.push<String>(AppRouter.draftsPath, extra: true);
    await _loadPicked(cubit, picked);
  }

  Future<void> _loadPicked(ComposerCubit cubit, String? draftId) async {
    if (draftId == null || !mounted || _left || cubit.isClosed) return;
    final result = await cubit.loadSavedDraft(draftId);
    // Leaving meanwhile, or about to (the session ended): no notice on the
    // page under it.
    if (!mounted || _left || cubit.sessionEnded) return;
    switch (result) {
      case DraftLoadResult.loaded:
        _controller.text = cubit.state.draft.text;
      case DraftLoadResult.gone:
        showAppSnack(context, kDraftGoneMessage);
      case DraftLoadResult.blockedByMedia:
        showAppSnack(context, kDraftNeedsNoMediaMessage);
    }
  }

  void _droppedOldestNotice(ScaffoldMessengerState messenger) {
    messenger.showAppSnack(
      'Saved. Your oldest unsent post was removed to make room (50 is '
      'the most).',
    );
  }

  /// Opens the Schedule dialog and applies its answer. [notice] is a server
  /// refusal of the time, shown under the pickers.
  Future<void> _openSchedule(BuildContext context, {String? notice}) async {
    final cubit = context.read<ComposerCubit>();
    final draft = _ComposerSnapshot(cubit);
    if (!draft.canSchedule) {
      // Scheduling went off since this page was built.
      _scheduleAvailabilityMayHaveChanged(cubit);
      return;
    }
    final result = await showScheduleDialog(
      context,
      initial: draft.state.scheduledAt,
      hasMedia: draft.state.hasAttachments,
      notice: notice,
      clock: widget.scheduleClock,
    );
    if (!context.mounted || _left || cubit.isClosed || cubit.sessionEnded) {
      return;
    }
    if (result is ScheduleChosen && !cubit.canSchedule) {
      _scheduleAvailabilityMayHaveChanged(cubit);
      return;
    }
    switch (result) {
      case ScheduleChosen(:final publishAt):
        cubit.scheduleChanged(publishAt);
      case ScheduleRemoved():
        cubit.scheduleChanged(null);
      case ScheduleOpenList():
        // push, never go: the draft stays here underneath.
        await _showScheduledList(GoRouter.of(context), cubit);
      case null:
        break;
    }
  }

  /// A draft send was stopped, or the server knew its key: the user
  /// looks at what was sent, sends again on purpose, or keeps editing.
  Future<void> _askSendConflict(
    BuildContext context,
    SendConflict conflict,
  ) async {
    final cubit = context.read<ComposerCubit>();
    final handle = viewerAuthorSnapshot(
      context.read<OnboardingBloc>().state.profile,
    ).handle;
    final choice = await showSendConflictDialog(context, conflict);
    if (!context.mounted) return;
    switch (choice) {
      case SendConflictChoice.look:
        // The composer and its draft stay underneath; coming back is a tap.
        unawaited(
          context.push(
            conflict == SendConflict.pendingSchedule
                ? AppRouter.scheduledPostsPath
                : AppRouter.profilePath(handle),
          ),
        );
      case SendConflictChoice.sendAnyway:
        unawaited(cubit.sendAnyway());
      case null:
        break;
    }
  }

  void _onState(BuildContext context, ComposerState state) {
    // Leaving already (posted, closed, or the session ended): the cubit may
    // still emit until the route is gone, and none of it may act again.
    if (_left) return;
    // Signed out, or another account now (the composer was opened in an
    // ended session): leave at once, with any dialog or sheet open over it.
    // Nothing is asked and nothing is saved; the cubit sends nothing from
    // here on.
    if (state.sessionEnded) return _leave(context);
    final notice = state.audienceNotice;
    if (notice != null) {
      context.read<ComposerCubit>().audienceNoticeShown();
      showAppSnack(context, notice.message);
    }
    final conflict = state.sendConflict;
    if (conflict != null) {
      context.read<ComposerCubit>().sendConflictShown();
      unawaited(_askSendConflict(context, conflict));
      return;
    }
    final scheduled = state.scheduledNotice;
    if (scheduled != null) {
      _onScheduled(context, scheduled);
      return;
    }
    // Handed to the session's sender: back to Home, where the status row
    // shows the post going out (uploads and CreatePost run there).
    if (state.status == ComposerStatus.handedOff) {
      return _leave(context, home: true);
    }
    if (state.status == ComposerStatus.posted) {
      if (state.pollNotAdded) _warnPollNotAdded(context, state.created!);
      if (state.communityNotApplied && !state.pollNotAdded) {
        _warnNotApplied(context, state.created!, kCommunityNotAddedMessage);
      }
      // The server echoed another audience than the one sent.
      // The messenger is app-level, so the snackbar outlives this screen.
      if (state.replyPolicyNotApplied) {
        showAppSnack(context, kReplyPolicyNotAppliedMessage);
      } else if (state.answer != null) {
        showAppSnack(context, kStoryAnswerPosted);
      }
      return _leave(context);
    }
    final error = state.error;
    // The server refused the time (too soon, too far): reopen the dialog
    // with the reason instead of a snackbar.
    if (error is ValidationException &&
        error.field == 'publish_at' &&
        state.isScheduling) {
      context.read<ComposerCubit>().errorShown();
      unawaited(_openSchedule(context, notice: scheduleErrorMessage(error)));
      return;
    }
    if (error is SubscriptionRequiredException) {
      context.read<ComposerCubit>().errorShown();
      unawaited(_plusNeeded(context, error));
      return;
    }
    // EmailNotVerified swaps in VerifyEmailView (see build); everything else
    // is a snackbar, once.
    if (error != null && error is! EmailNotVerifiedException) {
      showAppSnack(
        context,
        state.uploadFailed
            ? uploadErrorMessage(
                error,
                gif:
                    widget.mediaEnabled &&
                    context.read<AttachmentsCubit>().state.hasGif,
                video:
                    widget.mediaEnabled &&
                    context.read<AttachmentsCubit>().state.hasVideo,
              )
            : state.isScheduling || _refusedScheduling(error)
            ? scheduleErrorMessage(error)
            : state.answer != null && error is StateConflictException
            ? storyAnswerErrorMessage(error)
            : context.read<ComposerCubit>().quoteOfPostId.isNotEmpty
            ? quoteErrorMessage(error)
            : state.hasPlan
            ? planPostErrorMessage(error)
            : createPostErrorMessage(
                error,
                video:
                    widget.mediaEnabled &&
                    context.read<AttachmentsCubit>().state.hasVideo,
              ),
      );
      context.read<ComposerCubit>().errorShown();
    }
  }

  /// The post's words, or its poll's question.
  Widget _field(BuildContext context, ComposerState state, bool isQuote) {
    final cubit = context.read<ComposerCubit>();
    final style = ComposerWords.style(context);
    return TextField(
      key: _questionKey,
      controller: _controller,
      focusNode: _questionFocus,
      autofocus: true,
      enabled: !state.isSubmitting,
      maxLines: null,
      // Room to start in, or two lines above what is attached.
      minLines:
          state.hasPoll || state.hasAttachments || state.hasPlan || isQuote
          ? 2
          : 3,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(kComposerInputCap)],
      style: style,
      decoration: InputDecoration(
        hintText: state.hasPoll
            ? kPollQuestionHint
            : state.answer != null
            ? state.answer?.reason?.question ?? 'Tell the full story'
            : isQuote
            ? 'Add a comment'
            // One prompt on every layout.
            : 'What’s your plan?',
        hintStyle: style.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        isDense: true,
        contentPadding: EdgeInsets.zero,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
      ),
      onChanged: cubit.textChanged,
      // A GIF or image from the keyboard (Gboard's GIF tab) joins the
      // attachments like a picked one; same rules, same limits.
      contentInsertionConfiguration: widget.mediaEnabled
          ? ContentInsertionConfiguration(
              allowedMimeTypes: AttachmentsCubit.insertableMimeTypes,
              onContentInserted: (content) {
                final data = content.data;
                if (data == null) return;
                unawaited(
                  context.read<AttachmentsCubit>().insertContent(
                    mimeType: content.mimeType,
                    bytes: data,
                    rules: cubit.rules,
                  ),
                );
              },
            )
          : null,
    );
  }

  /// Opens "Choose audience" and applies the answer.
  Future<void> _chooseAudience(
    BuildContext context,
    ComposerState state,
    BuildContext anchor, {
    required VoidCallback? onLabel,
  }) async {
    final cubit = context.read<ComposerCubit>();
    final picked = await showAudienceSheet(
      context,
      selected: state.audience,
      communities: state.communityChoices,
      anchor: anchor,
      onLabel: onLabel,
    );
    if (picked == null || cubit.isClosed) return;
    final plan = cubit.state.plan;
    cubit.audienceChanged(picked);
    if (plan != null && !cubit.state.hasPlan && context.mounted) {
      showAppSnack(
        context,
        'The plan was taken off: it belongs to another community.',
      );
    }
  }

  Future<void> _chooseLabel(BuildContext context) async {
    final cubit = context.read<ComposerCubit>();
    final picked = await _chooseContentLabel(context, cubit.state.contentLabel);
    if (picked != null && !cubit.isClosed) cubit.contentLabelChanged(picked);
  }

  /// The viewer's own plans; picking one shares it on the post.
  Future<void> _choosePlan(BuildContext context, BuildContext anchor) async {
    final cubit = context.read<ComposerCubit>();
    // The server takes only a plan the author hosts; a community's plan can
    // only go in a post to that community.
    final view = await showPlanPicker(
      context,
      anchor: anchor,
      role: beacons.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER,
      offered: (view) =>
          view.viewer.canManage &&
          (cubit.canChooseCommunity || view.beacon.communityId.isEmpty),
      empty: 'You have no plans coming up. Plans you host can be shared here.',
    );
    if (view == null || cubit.isClosed) return;
    final plan = view.beacon;
    cubit.planAdded(
      DraftPlan(
        id: plan.beaconId,
        title: plan.title,
        activity: plan.activity.value,
        startAt: plan.startAt.toDateTime(),
        communityId: plan.communityId,
      ),
    );
  }

  bool _promptOpen = false;

  Future<void> _requestClose(BuildContext context) async {
    if (_left || _promptOpen) return;
    final cubit = context.read<ComposerCubit>();
    final draft = _ComposerSnapshot(cubit);
    if (draft.state.isSubmitting) return;
    _promptOpen = true;
    try {
      await _confirmClose(context, cubit, draft);
    } finally {
      _promptOpen = false;
    }
  }

  /// Leaves the screen. What it asks depends on [ComposerCubit.leaveAction]:
  /// with unsent posts on and something typed, "Save post?" (Save keeps the
  /// row, Discard deletes it); with only media attached (or unsent posts off)
  /// the old "Discard this post?" because media is never kept. Never while the
  /// post is being sent.
  Future<void> _confirmClose(
    BuildContext context,
    ComposerCubit cubit,
    _ComposerSnapshot draft,
  ) async {
    final gif =
        widget.mediaEnabled && context.read<AttachmentsCubit>().state.hasGif;
    switch (draft.leaveAction) {
      case LeaveAction.none:
        break;
      case LeaveAction.discardMedia:
        final discard = await showAppAlertConfirm(
          context,
          title: 'Discard this post?',
          message: gif
              ? 'Your GIF will not be saved.'
              : 'Your photos will not be saved.',
          confirmLabel: 'Discard',
          cancelLabel: 'Keep editing',
          destructive: true,
        );
        if (!discard || !context.mounted) return;
        await cubit.discardDraft();
      case LeaveAction.savePrompt:
        final choice = await showSavePostDialog(
          context,
          mediaNote: draft.mediaNote(gif),
        );
        if (choice == null || !context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        if (choice == SavePostChoice.save) {
          final result = await cubit.saveDraft();
          if (result == DraftSaveResult.failed) {
            messenger.showAppSnack(kDraftNotSavedMessage);
            return;
          }
          if (result == DraftSaveResult.savedDroppedOldest) {
            _droppedOldestNotice(messenger);
          }
        } else {
          await cubit.discardDraft();
        }
    }
    if (!context.mounted) return;
    _leave(context);
  }

  /// Set by the first [_leave]: the composer leaves once. A second pop would
  /// take the page under it (or `go` Home would reset the stack).
  bool _left = false;

  /// Back to where the composer was opened from (Home when it was the first
  /// page), closing first whatever is open over it. Once only.
  void _leave(BuildContext context, {bool home = false}) {
    if (_left) return;
    _left = true;
    // Already off the stack (a sign-out redirect replaced it): popping or
    // going Home now would take the new stack's page.
    if (!closeRoutesAbove(context)) return;
    if (home) {
      context.go(AppRouter.homePath);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ComposerCubit, ComposerState>(
      // Attachment progress re-emits the state many times; side effects
      // (pop, snackbar) must run once per status or error change only.
      listenWhen: (prev, curr) =>
          prev.status != curr.status ||
          prev.sessionEnded != curr.sessionEnded ||
          !identical(prev.error, curr.error) ||
          prev.sendConflict != curr.sendConflict ||
          prev.audienceNotice != curr.audienceNotice ||
          !identical(prev.scheduledNotice, curr.scheduledNotice),
      listener: _onState,
      builder: (context, state) {
        final cubit = context.read<ComposerCubit>();
        final isQuote = cubit.quoteOfPostId.isNotEmpty;
        // A time is only shown (and "Schedule" only written) while the
        // composer can still schedule: never a line the button cannot honour.
        final snapshot = _ComposerSnapshot(cubit);
        final scheduling = snapshot.scheduling;
        // One rule decides which tools are on; the cubit owns it so its own
        // guards read the same answer.
        final rules = cubit.rules;
        final submitting = state.isSubmitting;
        // Back (system gesture, browser) is blocked while the post is being
        // sent, and asks first when photos are attached. There is no cancel
        // for an upload in flight. Applies to the verify-email view too: it
        // replaces the composer, but the attachments are still held.
        if (state.error is EmailNotVerifiedException) {
          return PopScope(
            canPop: snapshot.canLeaveFreely,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _requestClose(context);
            },
            child: VerifyEmailView(
              banner: createPostErrorMessage(state.error!),
              onBack: cubit.errorShown,
            ),
          );
        }
        return PopScope(
          canPop: snapshot.canLeaveFreely && panel == ComposerPanel.none,
          onPopInvokedWithResult: (didPop, _) {
            // Back closes an open panel first, even on an empty post.
            if (didPop || closePanel()) return;
            _requestClose(context);
          },
          child: SubmitShortcut(
            // Ctrl/Cmd+Enter posts, exactly when the Post button is on.
            canSubmit: () => _ComposerSnapshot(cubit).canSubmit,
            onSubmit: cubit.submit,
            child: Scaffold(
              body: SafeArea(
                child: AppMainColumn(
                  child: ComposerFrame(
                    title: state.answer != null
                        ? 'Post the full story'
                        : isQuote
                        ? 'Quote'
                        : 'New post',
                    onClose: submitting ? null : () => _requestClose(context),
                    onDrafts: cubit.draftsActive
                        ? () => _openDrafts(context)
                        : null,
                    action: AppPillButton(
                      label: scheduling ? 'Schedule' : 'Post',
                      compact: true,
                      busy: submitting,
                      busySemanticsLabel: scheduling ? 'Scheduling post' : null,
                      onPressed: snapshot.canSubmit ? cubit.submit : null,
                    ),
                    busy: submitting && scheduling,
                    onBodyTap: submitting ? null : _questionFocus.requestFocus,
                    body: _body(context, state, isQuote, scheduling),
                    tools: _tools(context, state, rules, isQuote, snapshot),
                    problem: state.draft.problem == null
                        ? null
                        : DraftProblemHint(
                            problem: state.draft.problem,
                            limit: state.draft.maxCodePoints,
                          ),
                    remaining: state.draft.remaining,
                    limit: state.draft.maxCodePoints,
                    panel: switch (panel) {
                      ComposerPanel.none => null,
                      ComposerPanel.emoji => emojiPanel(),
                      ComposerPanel.photos => _RecentPhotosPanel(
                        source: context.read<RecentPhotosSource>(),
                        camera: context.read<CameraPhotoService?>(),
                        block: rules.photo,
                        video: rules.video,
                        gif: rules.showGif ? rules.gif : null,
                        submitting: submitting,
                      ),
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// When it goes out, who sees it, the words, and what is attached.
  List<Widget> _body(
    BuildContext context,
    ComposerState state,
    bool isQuote,
    bool scheduling,
  ) {
    final cubit = context.read<ComposerCubit>();
    final submitting = state.isSubmitting;
    // The label has no pill of its own until one is chosen: the way to it is
    // at the foot of the sheet that is always there.
    final onLabel = cubit.canChooseContentLabel && !submitting
        ? () => unawaited(_chooseLabel(context))
        : null;
    final asksReply = cubit.canChooseReplyAudience;
    final pills = <Widget>[
      if (cubit.canChooseCommunity)
        Builder(
          builder: (pill) => ComposerPill(
            icon: DzIcons.people,
            label: state.audience.label,
            semanticsLabel: 'Choose audience, ${state.audience.label}',
            onPressed: submitting
                ? null
                : () => _chooseAudience(
                    context,
                    state,
                    pill,
                    onLabel: asksReply ? null : onLabel,
                  ),
          ),
        ),
      // A community post takes no reply policy: the cubit hides this one
      // while a community is chosen.
      if (asksReply)
        _ReplyAudiencePill(
          audience: state.replyAudience,
          onChanged: submitting ? null : cubit.replyAudienceChanged,
          onLabel: onLabel,
        ),
      if (cubit.canChooseContentLabel &&
          (state.contentLabel != PostContentLabel.none ||
              !(asksReply || cubit.canChooseCommunity)))
        ComposerPill(
          icon: DzIcons.tag,
          label: state.contentLabel == PostContentLabel.none
              ? 'Label'
              : state.contentLabel.displayLabel,
          semanticsLabel: state.contentLabel == PostContentLabel.none
              ? 'Add a label'
              : 'Label: ${state.contentLabel.displayLabel}',
          hint: 'Choose a label for this post',
          onPressed: onLabel,
        ),
    ];
    return [
      if (scheduling)
        ScheduleLine(
          publishAt: state.scheduledAt!,
          enabled: !submitting,
          onTap: () => _openSchedule(context),
        ),
      // Photos can be added after the schedule dialog showed the
      // link-visibility note.
      if (scheduling && state.hasAttachments)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: ScheduleImagesNote(compact: true),
        ),
      ComposerWords(
        avatarUrl: widget.avatarUrl,
        avatarName: widget.avatarName,
        children: [
          if (pills.isNotEmpty)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.smd,
              children: pills,
            ),
          if (state.answer case final answer?)
            _StoryReasons(
              selected: answer.reason,
              onPicked: submitting ? null : cubit.storyReasonPicked,
            ),
          _field(context, state, isQuote),
          if (widget.mediaEnabled && state.hasAttachments)
            AttachmentGrid(enabled: !submitting),
          if (isQuote) _QuotePreview(preview: widget.quotePreview),
          if (state.answer != null)
            _StoryAnswerNote(
              state: state,
              onQuoteOnly: submitting ? null : cubit.storyAnswerDropped,
            ),
          if (state.poll case final poll?)
            ComposerPollBuilder(
              poll: poll,
              durationClamped: state.pollDurationClamped,
              enabled: !submitting,
              onChoiceChanged: cubit.pollChoiceChanged,
              onChoiceAdded: cubit.pollChoiceAdded,
              onChoiceRemoved: cubit.pollChoiceRemoved,
              onLengthChanged: cubit.pollDurationChanged,
              onRemove: cubit.pollRemoved,
            ),
          if (state.hasPlan)
            _PlanPreview(
              plan: state.plan!,
              onRemove: submitting ? null : cubit.removePlan,
            ),
        ],
      ),
    ];
  }

  /// The one row of tools: what a post can carry (a plan early: it is what
  /// the app is for), then when it goes out.
  List<Widget> _tools(
    BuildContext context,
    ComposerState state,
    ComposerAttachmentRules rules,
    bool isQuote,
    _ComposerSnapshot snapshot,
  ) {
    final cubit = context.read<ComposerCubit>();
    final submitting = state.isSubmitting;
    final media = widget.mediaEnabled;
    // A phone that lends its photo library shows the recent photos (and the
    // camera) under the tools; elsewhere the button opens the picker.
    final recent = media && context.read<RecentPhotosSource?>() != null;
    // Rebuilds the row when the status loads, or Plus starts or ends.
    context.watch<SubscriptionCubit?>();
    final offer = subscriptionScheduleOffer(context);
    Widget tool(ComposerBlock block, String reason, Widget button) =>
        ComposerTool(
          blockedReason: block == ComposerBlock.none ? null : reason,
          onBlocked: (reason) => _showBlockedReason(context, reason),
          child: button,
        );
    return [
      if (media)
        ComposerMediaButton(
          photo: rules.photo,
          video: rules.video,
          gif: rules.showGif ? rules.gif : null,
          onPhotos: recent ? () => togglePanel(ComposerPanel.photos) : null,
          selected: panel == ComposerPanel.photos,
        ),
      if (rules.showPlan)
        tool(
          rules.plan,
          rules.plan.planTooltip,
          Builder(
            builder: (anchor) => ComposerToolButton(
              icon: DzIcons.plans,
              tooltip: state.hasPlan
                  ? 'Change the plan'
                  : rules.plan.planTooltip,
              selected: state.hasPlan,
              onPressed: !submitting && rules.plan == ComposerBlock.none
                  ? () => _choosePlan(context, anchor)
                  : null,
            ),
          ),
        ),
      if (rules.showPoll)
        tool(
          rules.poll,
          rules.poll.pollTooltip,
          ComposerToolButton(
            icon: DzIcons.poll,
            tooltip: rules.poll.pollTooltip,
            selected: state.hasPoll,
            onPressed: submitting || rules.poll != ComposerBlock.none
                ? null
                : state.hasPoll
                ? _questionFocus.requestFocus
                : cubit.pollAdded,
          ),
        ),
      emojiTool(enabled: !submitting),
      if (watchDictation(context)) dictationTool(enabled: !submitting),
      // A time already set can always be changed or removed.
      if (snapshot.canSchedule &&
          (snapshot.scheduling || offer != ScheduleOffer.hidden))
        ComposerToolButton(
          icon: DzIcons.clock,
          tooltip: rules.schedule.scheduleTooltip,
          selected: snapshot.scheduling,
          onPressed: submitting || rules.schedule != ComposerBlock.none
              ? null
              : snapshot.scheduling || offer == ScheduleOffer.open
              ? () => _openSchedule(context)
              : () => _scheduleOrUpsell(context),
        ),
      if (!isQuote && isFeatureEnabled(context, kFeaturePosts))
        ComposerToolButton(
          icon: DzIcons.document,
          tooltip: 'Write an article',
          onPressed: submitting
              ? null
              : () => context.push(AppRouter.articlesPath),
        ),
    ];
  }
}
