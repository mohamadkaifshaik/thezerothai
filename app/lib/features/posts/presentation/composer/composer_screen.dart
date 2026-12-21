import '../post_subscription_policy.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../media/presentation/widgets/video_editor.dart';

import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/telemetry/usage_reporter.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/close_routes_above.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../../shared/widgets/post/card/embedded_post_card.dart';
import '../../../beacons/domain/beacons_feature_flag.dart';
import '../../../beacons/presentation/widgets/cards/post_beacon_embed.dart';
import '../../../../shared/widgets/post/card/post_card.dart'
    show kPostAvatarGap;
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
import '../../../search/domain/search_feature_flags.dart';
import '../../../search/presentation/bloc/trends_cubit.dart';
import '../../../search/presentation/widgets/trends/trends_loader.dart';
import '../../data/drafts_repository.dart';
import '../../data/posts_repository.dart';
import '../../domain/composer_attachment_rules.dart';
import '../../domain/composer_draft.dart';
import '../../domain/content_label.dart';
import '../../domain/post_text_rules.dart' show kMaxPostCodePoints;
import '../../domain/posts_feature_flag.dart';
import '../../domain/reply_audience.dart';
import '../../domain/viewer_author_snapshot.dart';
import 'composer_cubit.dart';
import '../drafts/pending_posts_cubit.dart';
import 'post_sender.dart';
import 'composer_route.dart';
import '../post_error_messages.dart';
import '../quote_gate.dart';
import 'audience_pill.dart';
import 'audience_sheet.dart';
import 'composer_extras_buttons.dart';
import 'composer_poll_builder.dart';
import '../drafts/draft_dialogs.dart';
import '../drafts/draft_problem_hint.dart';
import 'reply_audience_sheet.dart';
import '../scheduled/schedule_controls.dart';
import '../../../../shared/widgets/primitives/buttons/submit_shortcut.dart';
import '../scheduled/schedule_dialog.dart';
import 'send_conflict_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

part 'composer_exit_guard.dart';
part 'composer_phone.dart';
part 'composer_widgets.dart';

/// Shown when a picked draft could not be opened.
const kDraftGoneMessage = 'That draft is no longer available.';
const kDraftNeedsNoMediaMessage =
    'That draft has a poll. Remove your photos or GIF to open it.';

/// The server posted without the community (an older revision
/// dropped the field), so the post is open to everyone.
const kCommunityNotAddedMessage = kCommunityNotAddedText;

/// Absolute paid text bound. The current verified tier controls the counter
/// and submit rules; a huge paste never makes every keystroke expensive.
const kComposerInputCap = 15000;

const _mobileToolSize = 44.0;

const _mobilePollIcon = DzIconData([
  DzRectShape(3, 3, 18, 18, rx: 3),
  DzPathShape('M8 16v-3M12 16V8M16 16v-5'),
]);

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

  /// The clock the Schedule dialog reads, both for the time it opens on and
  /// for the check on Confirm (null: the device clock). A seam for tests: the
  /// check moves with the real clock, so a test that opens the dialog and
  /// presses Confirm either side of a minute boundary would be refused.
  final DateTime Function()? scheduleClock;

  @override
  Widget build(BuildContext context) {
    if (quoteOfPostId.isNotEmpty && !quoteCreationAllowed(context)) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            icon: const DzIcon(DzIcons.close, size: 22),
            onPressed: () => context.canPop()
                ? context.pop()
                : context.go(AppRouter.homePath),
          ),
          title: const Text('Quote'),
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
            !_planAttached(context) &&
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

  /// A plan is attached: asked for, no quote, and both flags on.
  bool _planAttached(BuildContext context) =>
      planId.isNotEmpty &&
      quoteOfPostId.isEmpty &&
      featureEnabledSnapshot(context, kFeatureBeacons) &&
      featureEnabledSnapshot(context, kFeaturePostBeaconEmbed);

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
    final communitiesOn =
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
            beaconId: _planAttached(context) ? planId : '',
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
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(state.refusal ?? kPickFailedMessage),
                    ),
                  );
                if (state.refusal != null) {
                  cubit.refusalShown();
                } else {
                  cubit.pickFailureShown();
                }
              },
              child: _ComposerView(
                mediaEnabled: mediaEnabled,
                quotePreview: quotePreview,
                planPreview: planPreview,
                avatarUrl: viewerAuthorSnapshot(profile).avatarUrl,
                avatarName: profile?.displayName ?? '',
                handle: profile?.handle ?? '',
                scheduleClock: scheduleClock,
                initialText: initial?.text ?? '',
              ),
            )
          : _ComposerView(
              mediaEnabled: mediaEnabled,
              quotePreview: quotePreview,
              planPreview: planPreview,
              avatarUrl: viewerAuthorSnapshot(profile).avatarUrl,
              avatarName: profile?.displayName ?? '',
              handle: profile?.handle ?? '',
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
    this.handle = '',
    this.quotePreview,
    this.planPreview,
    this.scheduleClock,
    this.initialText = '',
  });

  /// The text a continued draft starts with.
  final String initialText;

  final bool mediaEnabled;
  final pb.EmbeddedPost? quotePreview;
  final pb.BeaconPreview? planPreview;

  /// The viewer's avatar and its initials fallback.
  final String avatarUrl;
  final String avatarName;

  /// The viewer's handle, shown on the phone page.
  final String handle;

  /// [ComposerScreen.scheduleClock].
  final DateTime Function()? scheduleClock;

  @override
  State<_ComposerView> createState() => _ComposerViewState();
}

class _ComposerViewState extends State<_ComposerView> {
  late final _controller = TextEditingController(text: widget.initialText);
  final _questionFocus = FocusNode();

  /// The phone page's keyboard/tray panel: Back closes its tray first.
  final _phonePanel = GlobalKey<_PhoneBottomPanelState>();
  final _phoneTrayOpened = ValueNotifier<bool>(false);
  final _questionKey = GlobalKey();

  @override
  void dispose() {
    _phoneTrayOpened.dispose();
    _questionFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// The server turned scheduling off: the cubit has already dropped the
  /// schedule, but the error is still about scheduling.
  bool _refusedScheduling(AppException error) =>
      error is FeatureDisabledException &&
      error.feature == kFeatureScheduledPosts;

  /// SchedulePost succeeded: the cubit has reset the composer, so clear the
  /// field, and say when the post will go out (the time the server stored).
  /// The messenger is app-level; "View" opens the Scheduled list.
  void _onScheduled(BuildContext context, pb.ScheduledPost scheduled) {
    _controller.clear();
    final router = GoRouter.of(context);
    final cubit = context.read<ComposerCubit>();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            scheduledToastText(
              scheduled,
              use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
            ),
          ),
          action: scheduledToastHasView(scheduled)
              ? SnackBarAction(
                  label: 'View',
                  onPressed: () => unawaited(_showScheduledList(router, cubit)),
                )
              : null,
        ),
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
              TextButton(
                onPressed: messenger.hideCurrentSnackBar,
                child: const Text('Keep'),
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
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't delete the post. Try again.")),
        );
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
        _notice(kDraftGoneMessage);
      case DraftLoadResult.blockedByMedia:
        _notice(kDraftNeedsNoMediaMessage);
    }
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _droppedOldestNotice(ScaffoldMessengerState messenger) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Saved. Your oldest unsent post was removed to make room (50 is '
            'the most).',
          ),
        ),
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
      _notice(notice.message);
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
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(kReplyPolicyNotAppliedMessage)),
          );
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
    // EmailNotVerified swaps in VerifyEmailView (see build); everything else
    // is a snackbar, once.
    if (error != null && error is! EmailNotVerifiedException) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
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
            ),
          ),
        );
      context.read<ComposerCubit>().errorShown();
    }
  }

  TextStyle? _fieldStyle(BuildContext context, {required bool phone}) =>
      Theme.of(context).textTheme.bodyLarge?.copyWith(
        fontSize: phone ? 20 : AppTypeTokens.replyFieldSizeDialog,
        height: phone ? 28 / 20 : AppTypeTokens.replyFieldLineHeightDialog,
        fontWeight: AppTypeTokens.weightBody,
      );

  /// The avatar and the post text. Fills the available height without a
  /// poll; with one it is the poll's question (two lines to start, growing),
  /// inside the scroll view that also holds the builder. On the phone page
  /// ([mobilePost]) only the field: the page lays out the rest.
  Widget _questionArea(
    BuildContext context,
    ComposerState state,
    bool isQuote, {
    required bool scrolls,
    bool mobilePost = false,
  }) {
    final cubit = context.read<ComposerCubit>();
    final hasPoll = state.hasPoll;
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final textStyle = _fieldStyle(
      context,
      phone: mobilePost,
    )?.copyWith(color: mobilePost && light ? AppPostDetail.inkLight : null);
    Widget field = TextField(
      key: _questionKey,
      controller: _controller,
      focusNode: _questionFocus,
      // The phone page opens on the attachment tray, as in the design; the
      // keyboard comes up when the text is tapped.
      autofocus: true,
      enabled: !state.isSubmitting,
      expands: !scrolls,
      maxLines: null,
      minLines: hasPoll
          ? 2
          : scrolls
          ? 3
          : null,
      textAlignVertical: TextAlignVertical.top,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(kComposerInputCap)],
      style: textStyle,
      decoration: InputDecoration(
        hintText: hasPoll
            ? kPollQuestionHint
            : isQuote
            ? 'Add a comment'
            // One prompt on every layout (desktop said "Start a thought…").
            : 'What’s your plan?',
        hintStyle: textStyle?.copyWith(
          color: mobilePost && light
              ? AppPostDetail.mutedLight
              : theme.colorScheme.onSurfaceVariant,
        ),
        isCollapsed: mobilePost,
        // On the phone page the text lines up with the avatar's edge; the
        // theme's field padding would indent it.
        contentPadding: mobilePost ? EdgeInsets.zero : null,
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
    if (mobilePost) {
      return hasPoll
          ? field
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 112),
              child: field,
            );
    }
    final audience = cubit.canChooseCommunity
        ? Builder(
            builder: (pill) => AudiencePill(
              audience: state.audience,
              onTap: state.isSubmitting
                  ? null
                  : () => _chooseAudience(context, state, pill),
            ),
          )
        : null;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: AppAvatar.sized(
              url: widget.avatarUrl,
              size: AppAvatarSize.post,
              name: '',
            ),
          ),
          const SizedBox(width: kPostAvatarGap),
          Expanded(
            child: audience == null
                ? field
                : Column(
                    mainAxisSize: scrolls ? MainAxisSize.min : MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      audience,
                      if (scrolls) field else Expanded(child: field),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _insertText(
    BuildContext context,
    String token, {
    bool trailingSpace = false,
  }) {
    final value = _controller.value;
    final start = value.selection.isValid
        ? value.selection.start
        : value.text.length;
    final end = value.selection.isValid ? value.selection.end : start;
    final before = value.text.substring(0, start);
    final after = value.text.substring(end);
    final prefix = before.isEmpty || before.trimRight() != before ? '' : ' ';
    final suffix =
        trailingSpace || after.trimLeft() == after && after.isNotEmpty
        ? ' '
        : '';
    final inserted = '$prefix$token$suffix';
    final next = TextEditingValue(
      text: '$before$inserted$after',
      selection: TextSelection.collapsed(
        offset:
            start +
            prefix.length +
            token.length +
            (trailingSpace ? suffix.length : 0),
      ),
    );
    final capped = LengthLimitingTextInputFormatter(kComposerInputCap)
        .formatEditUpdate(value, next);
    if (capped.text != next.text) return;
    _controller.value = next;
    context.read<ComposerCubit>().textChanged(next.text);
    _questionFocus.requestFocus();
  }

  /// Opens "Choose audience" and applies the answer.
  Future<void> _chooseAudience(
    BuildContext context,
    ComposerState state,
    BuildContext anchor,
  ) async {
    final cubit = context.read<ComposerCubit>();
    final picked = await showAudienceSheet(
      context,
      selected: state.audience,
      communities: state.communityChoices,
      anchor: anchor,
    );
    if (picked != null && !cubit.isClosed) cubit.audienceChanged(picked);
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
        final discard = await showAppMaterialDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Discard this post?'),
            content: Text(
              gif
                  ? 'Your GIF will not be saved.'
                  : 'Your photos will not be saved.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Keep editing'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );
        if (discard != true || !context.mounted) return;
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
        // A GIF is held by the AttachmentsCubit like photos; the composer
        // state only knows "something is attached", so split it here.
        final (_, attachBusy) = widget.mediaEnabled
            ? context.select<AttachmentsCubit, (bool, bool)>(
                (c) => (c.state.hasGif, c.state.isBusy),
              )
            : (false, false);
        // One rule decides which toolbar buttons are on; the cubit
        // owns it so its own guards read the same answer.
        final rules = cubit.rules;
        final poll = state.poll;
        // Composer mocks: full screen (phones, a cold start) puts Post in the
        // header; the tablet and desktop dialogs put it in the footer, by the
        // character ring.
        final phone =
            ComposerPresentationScope.of(context) ==
            ComposerPresentation.fullScreen;
        // A quote is a root post: on a phone it gets the same page.
        final mobilePost =
            phone && MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
        final theme = Theme.of(context);
        final light = theme.brightness == Brightness.light;
        final toolsColor = light
            ? AppPalette.tealText
            : context.appColors.accentText;
        final photo = widget.mediaEnabled
            ? AddPhotoButton(
                block: rules.photo,
                outlineIcon: mobilePost ? const DzIcon(DzIcons.image) : null,
              )
            : null;
        final gif = rules.showGif
            ? ComposerGifButton(
                block: rules.gif,
                enabled: !state.isSubmitting && !attachBusy,
                onPressed: () => context.read<AttachmentsCubit>().pickGif(),
              )
            : null;
        final pollButton = rules.showPoll
            ? ComposerPollButton(
                block: rules.poll,
                enabled: !state.isSubmitting,
                selected: state.hasPoll,
                outlineIcon: mobilePost ? const DzIcon(_mobilePollIcon) : null,
                onPressed: state.hasPoll
                    ? _questionFocus.requestFocus
                    : cubit.pollAdded,
              )
            : null;
        final article = !isQuote && isFeatureEnabled(context, kFeaturePosts)
            ? ComposerArticleButton(
                enabled: !state.isSubmitting,
                outlineIcon: mobilePost ? const DzIcon(DzIcons.document) : null,
                onPressed: () => context.push(AppRouter.articlesPath),
              )
            : null;
        final schedule = snapshot.canSchedule
            ? ScheduleButton(
                scheduled: scheduling,
                enabled:
                    !state.isSubmitting && rules.schedule == ComposerBlock.none,
                tooltip: rules.schedule.scheduleTooltip,
                outlineIcon: mobilePost
                    ? DzIcon(
                        scheduling ? DzIcons.calendarCheck : DzIcons.calendar,
                      )
                    : null,
                onPressed: () => _openSchedule(context),
              )
            : null;
        final video = widget.mediaEnabled
            ? _AddVideoButton(
                enabled:
                    !state.isSubmitting &&
                    !attachBusy &&
                    !state.hasAttachments &&
                    !state.hasPoll,
                mobileColor: mobilePost ? toolsColor : null,
              )
            : null;
        final toolRow = Row(
          mainAxisSize: MainAxisSize.min,
          children: mobilePost
              ? [
                  ?photo,
                  ?video,
                  IconButton(
                    tooltip: 'Add hashtag',
                    icon: const DzIcon(DzIcons.hash),
                    onPressed: state.isSubmitting
                        ? null
                        : () => _insertText(context, '#'),
                  ),
                  IconButton(
                    tooltip: 'Mention someone',
                    icon: const DzIcon(DzIcons.at),
                    onPressed: state.isSubmitting
                        ? null
                        : () => _insertText(context, '@'),
                  ),
                  ?schedule,
                  ?pollButton,
                  ?article,
                  ?gif,
                ]
              : [?photo, ?gif, ?pollButton, ?article, ?schedule, ?video],
        );
        final post = AppPillButton(
          label: scheduling ? 'Schedule' : 'Post',
          variant: phone ? AppButtonVariant.navy : AppButtonVariant.primary,
          compact: true,
          size: mobilePost
              ? AppButtonSize.composeHeader
              : AppButtonSize.regular,
          busy: state.isSubmitting,
          busySemanticsLabel: scheduling ? 'Scheduling post' : null,
          onPressed: snapshot.canSubmit ? cubit.submit : null,
        );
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
        return ValueListenableBuilder<bool>(
          // A tray opened with + takes Back first, even on an empty post.
          valueListenable: _phoneTrayOpened,
          builder: (context, trayOpened, child) => PopScope(
            canPop: snapshot.canLeaveFreely && !trayOpened,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (_phonePanel.currentState?.closeTray() ?? false) return;
              _requestClose(context);
            },
            child: child!,
          ),
          child: SubmitShortcut(
            // Ctrl/Cmd+Enter posts, exactly when the Post button is on.
            canSubmit: () => _ComposerSnapshot(cubit).canSubmit,
            onSubmit: cubit.submit,
            child: Scaffold(
              backgroundColor: mobilePost && light ? AppPalette.pearl : null,
              // The keyboard shrinks the body, so the field and the bottom bar
              // (photos, counter) stay above it. The phone page keeps the
              // keyboard's room itself: its bottom panel holds the keyboard
              // or the tray, and pads for the navigation bar.
              resizeToAvoidBottomInset: !mobilePost,
              body: SafeArea(
                bottom: !mobilePost,
                child: AppMainColumn(
                  child: mobilePost
                      ? _phonePage(
                          context,
                          state,
                          isQuote: isQuote,
                          snapshot: snapshot,
                          rules: rules,
                          attachBusy: attachBusy,
                          post: post,
                        )
                      : Column(
                          children: [
                            _ComposerHeader(
                              title: isQuote ? 'Quote' : 'New post',
                              mobilePost: mobilePost,
                              onClose: state.isSubmitting
                                  ? null
                                  : () => _requestClose(context),
                              onDrafts: cubit.draftsActive
                                  ? () => _openDrafts(context)
                                  : null,
                              post: phone ? post : null,
                            ),
                            if (phone && !mobilePost) const Divider(height: 1),
                            // The header announces "Scheduling post"; this bar is
                            // only the picture of it.
                            if (state.isSubmitting && scheduling)
                              const ExcludeSemantics(
                                child: LinearProgressIndicator(minHeight: 2),
                              ),
                            Expanded(
                              child:
                                  !mobilePost &&
                                      poll == null &&
                                      !isQuote &&
                                      !scheduling
                                  ? _questionArea(
                                      context,
                                      state,
                                      isQuote,
                                      scrolls: false,
                                    )
                                  // Supplemental content shares the input's viewport
                                  // when the keyboard or large text limits its height.
                                  : SingleChildScrollView(
                                      child: Column(
                                        children: [
                                          if (scheduling)
                                            ScheduleLine(
                                              publishAt: state.scheduledAt!,
                                              enabled: !state.isSubmitting,
                                              onTap: () =>
                                                  _openSchedule(context),
                                            ),
                                          // Photos can be added after the schedule
                                          // dialog showed the link-visibility note.
                                          if (scheduling &&
                                              state.hasAttachments)
                                            const Padding(
                                              padding:
                                                  EdgeInsetsDirectional.fromSTEB(
                                                    AppSpacing.md,
                                                    0,
                                                    AppSpacing.md,
                                                    AppSpacing.sm,
                                                  ),
                                              child: ScheduleImagesNote(
                                                compact: true,
                                              ),
                                            ),
                                          _questionArea(
                                            context,
                                            state,
                                            isQuote,
                                            scrolls: true,
                                            mobilePost: mobilePost,
                                          ),
                                          // The quoted post sits below the input
                                          // and scrolls with it, so the keyboard
                                          // never hides what is being typed. On a
                                          // phone it is in the text column.
                                          if (isQuote && !mobilePost)
                                            _QuotePreview(
                                              preview: widget.quotePreview,
                                            ),
                                          if (poll != null)
                                            Padding(
                                              padding:
                                                  const EdgeInsetsDirectional.fromSTEB(
                                                    AppSpacing.md,
                                                    0,
                                                    AppSpacing.md,
                                                    AppSpacing.md,
                                                  ),
                                              child: ComposerPollBuilder(
                                                poll: poll,
                                                durationClamped:
                                                    state.pollDurationClamped,
                                                enabled: !state.isSubmitting,
                                                onChoiceChanged:
                                                    cubit.pollChoiceChanged,
                                                onChoiceAdded:
                                                    cubit.pollChoiceAdded,
                                                onChoiceRemoved:
                                                    cubit.pollChoiceRemoved,
                                                onLengthChanged:
                                                    cubit.pollDurationChanged,
                                                onRemove: cubit.pollRemoved,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                            ),
                            if (state.hasPlan)
                              _PlanPreview(
                                preview: widget.planPreview,
                                onRemove: state.isSubmitting
                                    ? null
                                    : cubit.removePlan,
                              ),
                            if (widget.mediaEnabled && !mobilePost)
                              AttachmentGrid(enabled: !state.isSubmitting),
                            if (cubit.canChooseContentLabel)
                              _ContentLabelBar(
                                selected: state.contentLabel,
                                enabled: !state.isSubmitting,
                                onChanged: cubit.contentLabelChanged,
                              ),
                            // A community post takes no reply policy:
                            // the cubit hides this control while one is chosen.
                            if (cubit.canChooseReplyAudience)
                              _ReplyAudienceLink(
                                audience: state.replyAudience,
                                enabled: !state.isSubmitting,
                                onChanged: cubit.replyAudienceChanged,
                              ),
                            Divider(
                              height: 1,
                              thickness: mobilePost ? 1 : null,
                              color: mobilePost
                                  ? AppPostDetail.rule(context)
                                  : null,
                            ),
                            Padding(
                              padding: mobilePost
                                  ? const EdgeInsets.fromLTRB(8, 4, 8, 10)
                                  : const EdgeInsetsDirectional.fromSTEB(
                                      AppSpacing.sm,
                                      AppSpacing.xs,
                                      AppSpacing.md,
                                      AppSpacing.xs,
                                    ),
                              // Photos at the start, the counter at the end; the hint
                              // (when there is one) takes the space between.
                              child: Row(
                                children: [
                                  // Scrolls sideways when the ring and the count leave
                                  // it too little room (large text on a small phone).
                                  Expanded(
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: mobilePost
                                          ? IconButtonTheme(
                                              data: IconButtonThemeData(
                                                style: IconButton.styleFrom(
                                                  foregroundColor: toolsColor,
                                                  disabledForegroundColor:
                                                      theme.disabledColor,
                                                  fixedSize: const Size.square(
                                                    _mobileToolSize,
                                                  ),
                                                  minimumSize:
                                                      const Size.square(
                                                        _mobileToolSize,
                                                      ),
                                                  padding: EdgeInsets.zero,
                                                  iconSize: 22,
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                  visualDensity:
                                                      VisualDensity.standard,
                                                ),
                                              ),
                                              child: toolRow,
                                            )
                                          : toolRow,
                                    ),
                                  ),
                                  DraftProblemHint(
                                    problem: state.draft.problem,
                                    limit: state.draft.maxCodePoints,
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (mobilePost)
                                        Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                start: 8,
                                                end: 8,
                                              ),
                                          child: CharacterCounter(
                                            remaining: state.draft.remaining,
                                            limit: state.draft.maxCodePoints,
                                            compactFraction: true,
                                          ),
                                        )
                                      else
                                        CharacterCounter.ring(
                                          remaining: state.draft.remaining,
                                          ringOf: kMaxPostCodePoints,
                                          ringSize: phone
                                              ? AppSize.counterRingPhone
                                              : AppSize.counterRing,
                                        ),
                                      if (!phone) ...[
                                        const SizedBox(width: AppSpacing.smd),
                                        post,
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ContentLabelBar extends StatelessWidget {
  const _ContentLabelBar({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final PostContentLabel selected;
  final bool enabled;
  final ValueChanged<PostContentLabel> onChanged;

  static const _choices = [
    PostContentLabel.fact,
    PostContentLabel.opinion,
    PostContentLabel.rumor,
    PostContentLabel.humor,
    PostContentLabel.question,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final choice in _choices) ...[
              Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                child: ChoiceChip(
                  label: Text(choice.displayLabel),
                  selected: selected == choice,
                  visualDensity: VisualDensity.compact,
                  labelStyle: theme.textTheme.labelSmall?.copyWith(
                    color: selected == choice
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: enabled
                      ? (isSelected) => onChanged(
                          isSelected ? choice : PostContentLabel.none,
                        )
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
