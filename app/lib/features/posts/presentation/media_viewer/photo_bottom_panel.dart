import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/post/card/post_action_bar.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/follow_button.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../engagement/presentation/widgets/post_engagement_bar.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../graph/domain/graph_feature_flag.dart';
import '../../../graph/presentation/bloc/relationship_cubit.dart';
import '../../../media/domain/media_feature_flag.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/composer_attachment_rules.dart' show kFeatureGif;
import '../../domain/posts_feature_flag.dart';
import '../../domain/reply_audience.dart';
import '../../domain/reply_pickers.dart';
import '../../domain/reply_start.dart';
import '../../data/posts_repository.dart';
import '../../../../core/session/user_ids.dart';

/// How far a 44 dp round control's drawn circle sits inside its 48 dp tap
/// box.
const double kPhotoTapInset =
    (AppSpacing.minTapTarget - AppPostsLayout.photoButton) / 2;

/// The phone viewers' padding around their round top controls' 48 dp boxes
/// (Close and More options), at the top corners of the safe area: it takes
/// [kPhotoTapInset] off so the circles land on X's edges (20 dp in, 10 dp down).
const EdgeInsets kPhotoPhoneHeaderPadding = EdgeInsets.symmetric(
  horizontal: AppPostsLayout.photoHeaderPadH - kPhotoTapInset,
  vertical: AppPostsLayout.photoHeaderPadV - kPhotoTapInset,
);

/// The most of the screen's height the bottom panel may take; the photo keeps
/// the rest, so it always has a box to be drawn in.
const double kPhotoPanelMaxFraction = 0.6;

/// The most of the screen's height an opened caption may take before it
/// scrolls inside the panel.
const double kPhotoCaptionMaxFraction = 0.4;

/// Whether the photo viewer's panel offers "Post your reply" for [view]: the
/// `posts` flag and the `replies` sub-feature are on and the server has not
/// said this viewer may not reply (reply policy).
bool photoRepliesAllowed(BuildContext context, pb.PostView view) =>
    isFeatureEnabled(context, kFeaturePosts) &&
    isFeatureEnabled(context, kPostsSubFeatureReplies) &&
    !replyKnownNotAllowed(view);

/// The panel under the photo in the viewer, as in X's phone app: the author
/// row (avatar, name, handle, Follow), the post text clamped to two lines,
/// the action row and the "Post your reply" bar. It is part of the viewer's
/// controls (the viewer hides and shows it with them) and is drawn in the
/// dark theme whatever the app's.
///
/// [engagement] is the `engagement` flag: without it there is no action row.
///
/// [phone] picks the phone viewer's panel (X's phone app, under 600 dp):
/// the same scrim, padding and 60% cap, with [strip] on top, the handle
/// under the name, the grey Follow pill, the caption opening the post on a
/// tap (with the ALT chip for [altText] at the end of its row), the plain
/// action icons with their counts and X's reply bar (Photo, Emoji, Expand).
///
/// [replyBar] false leaves out "Post your reply" (the video viewer: X has
/// none there).
class PhotoBottomPanel extends StatelessWidget {
  const PhotoBottomPanel({
    super.key,
    required this.view,
    required this.engagement,
    this.phone = false,
    this.replyBar = true,
    this.sideBySide = false,
    this.altText = '',
    this.strip,
  });

  final pb.PostView view;
  final bool engagement;
  final bool phone;
  final bool replyBar;

  /// A landscape phone (the video viewer's full screen, as X's): the author
  /// and caption on the left, the actions beside them on the right.
  final bool sideBySide;

  /// The alt text of the photo on screen; empty draws no ALT chip.
  final String altText;

  /// The gallery's thumbnail strip, drawn at the top of the phone panel.
  /// Wide layouts ignore it.
  final Widget? strip;

  @override
  Widget build(BuildContext context) {
    if (phone) {
      return _PhonePanel(
        view: view,
        engagement: engagement,
        replyBar: replyBar,
        sideBySide: sideBySide,
        altText: altText,
        strip: strip,
      );
    }
    final post = view.post;
    final replies = replyBar && photoRepliesAllowed(context, view);
    return Theme(
      data: appViewerTheme,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AppGradients.photoScrimBottom,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          // At most 60% of the screen (the photo keeps the rest); taller
          // content (big text, a long caption opened, a landscape phone)
          // scrolls inside the panel.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              // Its own padding (above and below) is inside the 60%.
              maxHeight: math.max(
                0,
                MediaQuery.sizeOf(context).height * kPhotoPanelMaxFraction -
                    AppSpacing.xl -
                    AppSpacing.sm,
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AuthorRow(post: post),
                  if (post.text.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _ClampedText(text: post.text),
                  ],
                  if (engagement)
                    PostEngagementBar(
                      view: view,
                      style: PostActionBarStyle.photoViewer,
                      layout: PostActionBarLayout.spread,
                      iconSize: AppPhotoPanel.actionIcon,
                    ),
                  if (replies) _ReplyBar(postId: post.postId),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [userId]'s profile from a viewer; null for an author that is gone.
VoidCallback? viewerProfileOpener(BuildContext context, String userId) =>
    userId.isEmpty || isUnavailableUserId(userId)
    ? null
    : () => context.go(AppRouter.profileByIdPath(userId));

/// Avatar (40 dp), bold display name with the verified badge, grey @handle,
/// and the shared [FollowButton]. A tap on the avatar or name opens the
/// profile. Follow is hidden on the viewer's own posts and with `graph` off.
///
/// [phone]: the @handle on a line of its own under the name, and Follow as
/// the photo viewer's grey pill (X's phone app).
class _AuthorRow extends StatelessWidget {
  const _AuthorRow({required this.post, this.phone = false});

  final pb.Post post;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final author = post.author;
    final theme = Theme.of(context);
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final viewerId = context.read<OnboardingBloc>().state.myUserId;
    final showFollow =
        isFeatureEnabled(context, kFeatureGraph) &&
        author.userId.isNotEmpty &&
        !isUnavailableUserId(author.userId) &&
        author.userId != viewerId;
    final name = author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final nameText = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: AppFontSize.body,
        fontWeight: FontWeight.w700,
        color: AppColors.onPhotoBackground,
      ),
    );
    final handleText = Text(
      '@${author.handle}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: AppFontSize.body,
        color: AppPhotoPanel.muted,
      ),
    );
    final who = InkWell(
      onTap: viewerProfileOpener(context, author.userId),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Row(
          children: [
            AppAvatar(
              url: author.avatarUrl,
              name: author.displayName,
              radius: AppPhotoPanel.authorAvatar / 2,
            ),
            const SizedBox(width: AppSpacing.smd),
            Expanded(
              child: Semantics(
                link: true,
                label: 'Open profile of $name',
                excludeSemantics: true,
                child: phone
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(child: nameText),
                              if (verified != null) ...[
                                const SizedBox(width: AppSpacing.xs),
                                VerifiedBadge(
                                  kind: verified,
                                  nameStyle: nameText.style,
                                ),
                              ],
                            ],
                          ),
                          if (author.handle.isNotEmpty) handleText,
                        ],
                      )
                    : Row(
                        children: [
                          Flexible(child: nameText),
                          if (verified != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            VerifiedBadge(
                              kind: verified,
                              nameStyle: nameText.style,
                            ),
                          ],
                          if (author.handle.isNotEmpty) ...[
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(child: handleText),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!showFollow) return who;
    return Row(
      children: [
        Expanded(child: who),
        const SizedBox(width: AppSpacing.sm),
        PostAuthorFollowControl(author: author, photoViewer: phone),
      ],
    );
  }
}

/// The shared [FollowButton] with a [RelationshipCubit] of its own. The
/// relationship comes from the graph cache; on a miss it is loaded, and the
/// pill is drawn only once it is known (a pill-sized gap meanwhile, so the
/// row does not jump). A failed load draws nothing. Also Explore's viewer's.
class PostAuthorFollowControl extends StatefulWidget {
  const PostAuthorFollowControl({
    super.key,
    required this.author,
    this.photoViewer = false,
  });

  final common.AuthorSnapshot author;

  /// The phone viewer's grey pill ([FollowButton.photoViewer]).
  final bool photoViewer;

  @override
  State<PostAuthorFollowControl> createState() =>
      _PostAuthorFollowControlState();
}

class _PostAuthorFollowControlState extends State<PostAuthorFollowControl> {
  RelationshipCubit? _cubit;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final repository = context.read<GraphRepository>();
    final userId = widget.author.userId;
    final cached = repository.cached(userId);
    if (cached != null) {
      _cubit = _cubitFor(repository, cached);
    } else {
      unawaited(_load(repository, userId));
    }
  }

  RelationshipCubit _cubitFor(
    GraphRepository repository,
    graph.Relationship initial,
  ) => RelationshipCubit(
    graphRepository: repository,
    userId: widget.author.userId,
    initial: initial,
  );

  Future<void> _load(GraphRepository repository, String userId) async {
    try {
      final relationship = await repository.relationshipFor(userId);
      if (!mounted) return;
      setState(() => _cubit = _cubitFor(repository, relationship));
    } on Object {
      // The pill is a convenience: no pill rather than a wrong one.
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    if (cubit == null) {
      return _failed
          ? const SizedBox.shrink()
          : const SizedBox(
              key: ValueKey('follow-placeholder'),
              width: 77,
              height: 32,
            );
    }
    return BlocProvider.value(
      value: cubit,
      child: FollowButton(photoViewer: widget.photoViewer),
    );
  }
}

/// The post text, white 15/20, clamped to two lines with "Show more" (which
/// expands it in place). Nothing is drawn for empty text (the caller checks).
///
/// With [onTap] (the phone panel) there is no "Show more": the text ends in
/// an ellipsis after two lines and the whole of it is one link, "Open post".
class _ClampedText extends StatefulWidget {
  const _ClampedText({required this.text, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  State<_ClampedText> createState() => _ClampedTextState();
}

class _ClampedTextState extends State<_ClampedText> {
  static const _lines = 2;
  static const _fontSize = 15.0;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: _fontSize,
      height: 20 / _fontSize,
      color: AppColors.onPhotoBackground,
    );
    Widget text({int? maxLines}) => Text(
      widget.text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style,
    );
    final onTap = widget.onTap;
    if (onTap != null) {
      // Drawn as tall as its lines, tapped as at least 48 dp (the ring
      // above and below is reached through the panel's AppTapAreaHost). The
      // caption stays readable to screen readers as the link's value.
      return AppTapArea(
        child: Semantics(
          link: true,
          label: 'Open post',
          value: widget.text,
          excludeSemantics: true,
          onTap: onTap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: text(maxLines: _lines),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        painter.layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _expanded
                ? ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          MediaQuery.sizeOf(context).height *
                          kPhotoCaptionMaxFraction,
                    ),
                    child: SingleChildScrollView(child: text()),
                  )
                : text(maxLines: _lines),
            if (overflows && !_expanded)
              InkWell(
                onTap: () => setState(() => _expanded = true),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTapTarget,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: 1,
                    child: Text(
                      'Show more',
                      style: style?.copyWith(color: AppPhotoPanel.accent),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// "Post your reply": the viewer's avatar, a pill field and the Photo, GIF
/// and Emoji buttons. Each opens the reply composer for this post
/// ([ReplyStart]); Photo needs `media`, GIF `media` and `gif`.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.postId});

  final String postId;

  void _open(BuildContext context, ReplyStart start) =>
      context.push(AppRouter.composeReplyPath(postId, start: start));

  @override
  Widget build(BuildContext context) {
    final profile = context.read<OnboardingBloc>().state.profile;
    final posts = context.read<PostsRepository>();
    final pickers = ReplyPickers(
      mediaFlag: isFeatureEnabled(context, kFeatureMedia),
      gifFlag: isFeatureEnabled(context, kFeatureGif),
      mediaSub: posts.subFeatureEnabled(kPostsSubFeatureMedia),
      gifSub: posts.subFeatureEnabled(kFeatureGif),
    );
    final media = pickers.photo;
    final gif = pickers.gif;
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: AppFontSize.body, color: AppPhotoPanel.muted);
    Widget icon(IconData data, String label, ReplyStart start) => AppIconButton(
      icon: data,
      tooltip: label,
      color: AppPhotoPanel.accent,
      onPressed: () => _open(context, start),
    );
    return Row(
      children: [
        AppAvatar(
          url: profile?.avatarThumbUrl ?? '',
          name: profile?.displayName ?? '',
          radius: AppPhotoPanel.replyAvatar / 2,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Semantics(
            button: true,
            label: 'Post your reply',
            excludeSemantics: true,
            onTap: () => _open(context, ReplyStart.text),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(context, ReplyStart.text),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTapTarget,
                ),
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppPhotoPanel.replyField,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppPhotoPanel.replyFieldHeight,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: Text(
                            'Post your reply',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (media) icon(Icons.image_outlined, 'Add photo', ReplyStart.photo),
        if (gif) icon(Icons.gif_box_outlined, 'Add GIF', ReplyStart.gif),
        icon(Icons.emoji_emotions_outlined, 'Add emoji', ReplyStart.emoji),
      ],
    );
  }
}

/// X's reply bar under the phone viewer: a rounded [AppPhotoPanel.replyBar]
/// box, at least [AppPhotoPanel.replyBarHeight] tall with a hairline
/// [AppPhotoPanel.replyBarOutline], holding the viewer's 32 dp avatar, a
/// muted "Post your reply" and teal Photo (with `media`), Emoji and Expand
/// buttons with a soft teal glow (48 dp IconButtons inside the box). The field and Expand open
/// the reply composer for this post; Photo and Emoji open it with their
/// picker ([ReplyStart]). No GIF button (X has none here).
class _PhoneReplyBar extends StatelessWidget {
  const _PhoneReplyBar({required this.postId});

  final String postId;

  void _open(BuildContext context, ReplyStart start) =>
      context.push(AppRouter.composeReplyPath(postId, start: start));

  @override
  Widget build(BuildContext context) {
    final profile = context.read<OnboardingBloc>().state.profile;
    final posts = context.read<PostsRepository>();
    final photo = ReplyPickers(
      mediaFlag: isFeatureEnabled(context, kFeatureMedia),
      gifFlag: isFeatureEnabled(context, kFeatureGif),
      mediaSub: posts.subFeatureEnabled(kPostsSubFeatureMedia),
      gifSub: posts.subFeatureEnabled(kFeatureGif),
    ).photo;
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: AppFontSize.body, color: AppPhotoPanel.muted);
    Widget icon(IconData data, String label, ReplyStart start) => AppIconButton(
      icon: data,
      tooltip: label,
      color: AppPhotoPanel.accent,
      onPressed: () => _open(context, start),
    );
    return DecoratedBox(
      key: const ValueKey('photo-reply-bar'),
      decoration: BoxDecoration(
        color: AppPhotoPanel.replyBar,
        // X's one device pixel.
        border: Border.all(color: AppPhotoPanel.replyBarOutline, width: 0),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppPhotoPanel.replyBarHeight,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
          child: Row(
            children: [
              AppAvatar(
                url: profile?.avatarThumbUrl ?? '',
                name: profile?.displayName ?? '',
                radius: AppPhotoPanel.replyAvatar / 2,
              ),
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Post your reply',
                  excludeSemantics: true,
                  onTap: () => _open(context, ReplyStart.text),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _open(context, ReplyStart.text),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.minTapTarget,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                          child: Text(
                            'Post your reply',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (photo)
                icon(Icons.image_outlined, 'Add photo', ReplyStart.photo),
              icon(
                Icons.emoji_emotions_outlined,
                'Add emoji',
                ReplyStart.emoji,
              ),
              icon(Icons.open_in_full, 'Expand reply', ReplyStart.text),
            ],
          ),
        ),
      ),
    );
  }
}

/// The phone viewer's panel (X's phone app): the wide panel's scrim,
/// padding and 60% cap (scrolling inside it), holding top to bottom the
/// gallery [strip], the alt text card while ALT is on, the author row
/// (handle under the name, the grey Follow pill), the caption (two lines; a
/// tap opens the post) with the ALT chip at the end of its row, the plain
/// action icons spread across the row with their counts (no grey pills:
/// the owner's choice, 2026-12-05) and X's reply bar.
///
/// Everything but the reply bar has 16 dp side padding; the reply bar has
/// X's 8 dp. The [AppTapAreaHost] is outside all the side padding and inside
/// the vertical padding and the scroll view (a control scrolled out of view
/// takes no tap). The reply bar's buttons are full 48 dp IconButtons inside
/// its box, so they have no ring outside it.
class _PhonePanel extends StatefulWidget {
  const _PhonePanel({
    required this.view,
    required this.engagement,
    required this.replyBar,
    required this.sideBySide,
    required this.altText,
    required this.strip,
  });

  final pb.PostView view;
  final bool engagement;
  final bool replyBar;
  final bool sideBySide;
  final String altText;
  final Widget? strip;

  @override
  State<_PhonePanel> createState() => _PhonePanelState();
}

class _PhonePanelState extends State<_PhonePanel> {
  /// ALT is on: the alt text card shows (for every photo that has one, as
  /// the pages turn).
  bool _altShown = false;

  @override
  Widget build(BuildContext context) {
    final post = widget.view.post;
    final alt = widget.altText.trim();
    final altShown = _altShown && alt.isNotEmpty;
    final caption = post.text.trim();
    final replies =
        widget.replyBar && photoRepliesAllowed(context, widget.view);
    final strip = widget.strip;
    // Without the reply bar (the video viewer) the action row sits right
    // on the scrubber below it, as X's does.
    final bottom = widget.replyBar ? AppSpacing.sm : 0.0;
    return Theme(
      data: appViewerTheme,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AppGradients.photoScrimBottom,
        ),
        child: Padding(
          padding: EdgeInsets.only(top: AppSpacing.xl, bottom: bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              // Its own padding (above and below) is inside the 60%.
              maxHeight: math.max(
                0,
                MediaQuery.sizeOf(context).height * kPhotoPanelMaxFraction -
                    AppSpacing.xl -
                    bottom,
              ),
            ),
            // The host is inside the scroll view, so a control scrolled out
            // of view takes no tap, and around the side padding, so its
            // bounds hold the pill row's outer rings.
            child: SingleChildScrollView(
              child: AppTapAreaHost(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (strip != null) ...[
                            strip,
                            const SizedBox(height: AppSpacing.sm),
                          ],
                          if (altShown) ...[
                            AltCard(text: alt),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                          if (widget.sideBySide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _AuthorRow(post: post, phone: true),
                                      if (caption.isNotEmpty) ...[
                                        const SizedBox(height: AppSpacing.sm),
                                        _ClampedText(
                                          text: post.text,
                                          onTap: () => context.go(
                                            AppRouter.postPath(post.postId),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (widget.engagement) ...[
                                  const SizedBox(width: AppSpacing.md),
                                  SizedBox(
                                    width: AppPhotoPanel.sideActionsWidth,
                                    child: PostEngagementBar(
                                      view: widget.view,
                                      style: PostActionBarStyle.photoViewer,
                                      layout: PostActionBarLayout.spread,
                                      iconSize: AppPhotoPanel.actionIcon,
                                    ),
                                  ),
                                ],
                              ],
                            )
                          else ...[
                            _AuthorRow(post: post, phone: true),
                            if (caption.isNotEmpty || alt.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                children: [
                                  Expanded(
                                    child: caption.isEmpty
                                        ? const SizedBox.shrink()
                                        : _ClampedText(
                                            text: post.text,
                                            onTap: () => context.go(
                                              AppRouter.postPath(post.postId),
                                            ),
                                          ),
                                  ),
                                  if (alt.isNotEmpty) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    AltChip(
                                      shown: altShown,
                                      onPressed: () => setState(
                                        () => _altShown = !_altShown,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                            if (widget.engagement) ...[
                              const SizedBox(height: AppSpacing.sm),
                              PostEngagementBar(
                                view: widget.view,
                                // The video viewer's look before the phone
                                // panel: grey glyphs, the teal bookmark.
                                style: PostActionBarStyle.photoViewer,
                                layout: PostActionBarLayout.spread,
                                iconSize: AppPhotoPanel.actionIcon,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    if (replies) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppPhotoPanel.replyBarMargin,
                        ),
                        child: _PhoneReplyBar(postId: post.postId),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "ALT": a white-outlined chip that shows or hides the photo's alt text
/// (announced as a toggle, like the design's `aria-pressed`). A faint wash
/// marks it on. Its tap area is 48 dp.
class AltChip extends StatelessWidget {
  const AltChip({super.key, required this.shown, required this.onPressed});

  final bool shown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppPostsLayout.photoAltChipRadius);
    return AppTapArea(
      child: Semantics(
        button: true,
        toggled: shown,
        label: 'Alt text',
        excludeSemantics: true,
        onTap: onPressed,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('photo-alt-chip'),
            onTap: onPressed,
            borderRadius: radius,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppPostsLayout.photoAltChipHeight,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppPostsLayout.photoAltChipPadH,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: shown
                    ? AppColors.onPhotoBackground.withValues(
                        alpha: AppPostsLayout.photoButtonTint,
                      )
                    : null,
                border: Border.all(
                  color: AppColors.onPhotoBackground,
                  width: AppPostsLayout.photoAltChipBorder,
                ),
                borderRadius: radius,
              ),
              child: const Text(
                'ALT',
                style: TextStyle(
                  fontSize: AppPostsLayout.photoAltChipText,
                  fontWeight: FontWeight.w800,
                  color: AppColors.onPhotoBackground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Alt text: …" in a navy card above the author row (14/20, white).
class AltCard extends StatelessWidget {
  const AltCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      key: const ValueKey('photo-alt-card'),
      decoration: BoxDecoration(
        color: AppPostsLayout.photoAltCard,
        borderRadius: BorderRadius.circular(AppPostsLayout.photoAltCardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppPostsLayout.photoAltCardPadH,
          vertical: AppPostsLayout.photoAltCardPadV,
        ),
        child: Text(
          'Alt text: $text',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontSize: AppPostsLayout.photoAltCardText,
            height: 20 / AppPostsLayout.photoAltCardText,
            color: AppColors.onPhotoBackground,
          ),
        ),
      ),
    ),
  );
}

/// An entry of [PhotoMoreMenu].
enum _MoreAction { save, post, share, viewPost }

/// The viewer's "More options": X's round grey ⋮ button at the top end of the
/// viewer, opening Save photo, Post photo and Share (each only with its
/// callback) and View post. A phone passes no [onPost] or [onShare]: they are
/// in the sheet a hold on the photo opens. The menu is X's: a
/// near-black surface with no border and regular-weight labels, dropping
/// below the button.
class PhotoMoreMenu extends StatelessWidget {
  const PhotoMoreMenu({
    super.key,
    required this.onViewPost,
    this.onSave,
    this.onPost,
    this.onShare,
  });

  final VoidCallback onViewPost;
  final VoidCallback? onSave;
  final VoidCallback? onPost;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final entries = <(_MoreAction, String, Widget)>[
      if (onSave != null)
        (_MoreAction.save, 'Save photo', const DzIcon(DzIcons.download)),
      if (onPost != null)
        (_MoreAction.post, 'Post photo', const DzIcon(DzIcons.compose)),
      if (onShare != null)
        (_MoreAction.share, 'Share', const DzIcon(DzIcons.share)),
      (_MoreAction.viewPost, 'View post', const Icon(Icons.open_in_new)),
    ];
    final dark = appViewerTheme;
    return Theme(
      // This menu only: the app's other menus keep their navy and border.
      data: dark.copyWith(
        popupMenuTheme: dark.popupMenuTheme.copyWith(
          color: AppPhotoPanel.menu,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          position: PopupMenuPosition.under,
          labelTextStyle: WidgetStatePropertyAll(
            dark.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w400,
              color: AppColors.onPhotoBackground,
            ),
          ),
        ),
      ),
      // The chosen entry names its action, so the menu runs what was shown
      // even if Save turned up while it was open.
      child: PopupMenuButton<_MoreAction>(
        tooltip: 'More options',
        onSelected: (action) => switch (action) {
          _MoreAction.save => onSave?.call(),
          _MoreAction.post => onPost?.call(),
          _MoreAction.share => onShare?.call(),
          _MoreAction.viewPost => onViewPost(),
        },
        // The circle is 44 dp from its minimum size either way; with no
        // padding the menu hangs from the 48 dp tap box's bottom, and the
        // offset lifts it to the circle's (X: flush under the button).
        padding: EdgeInsets.zero,
        offset: const Offset(
          0,
          -(AppSpacing.minTapTarget - AppPostsLayout.photoButton) / 2,
        ),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppPostsLayout.photoButton),
          backgroundColor: AppPhotoPanel.pill,
          foregroundColor: AppColors.onPhotoBackground,
        ),
        icon: const Icon(Icons.more_vert, color: AppColors.onPhotoBackground),
        itemBuilder: (_) => [
          for (final (action, label, icon) in entries)
            PopupMenuItem<_MoreAction>(
              value: action,
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: AppSpacing.smd),
                  Flexible(child: Text(label)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
