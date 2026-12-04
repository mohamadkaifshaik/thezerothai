import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/widgets/app_tap_area.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/post/post_action_bar.dart';
import '../../../../shared/widgets/primitives/app_avatar.dart';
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
/// [phone] picks the phone viewer's footer (screen 37) instead: a flat
/// scrim, "Name · caption" beside a 32 dp avatar with Follow and the ALT
/// chip ([altText] of the photo shown; the chip shows it in a card above the
/// row), and white action glyphs without counts. The reply bar's starts move
/// to the header's [PhotoMoreMenu] there.
class PhotoBottomPanel extends StatelessWidget {
  const PhotoBottomPanel({
    super.key,
    required this.view,
    required this.engagement,
    this.phone = false,
    this.altText = '',
  });

  final pb.PostView view;
  final bool engagement;
  final bool phone;

  /// The alt text of the photo on screen; empty draws no ALT chip.
  final String altText;

  @override
  Widget build(BuildContext context) {
    if (phone) {
      return _PhonePanel(view: view, engagement: engagement, altText: altText);
    }
    final post = view.post;
    final replies = photoRepliesAllowed(context, view);
    return Theme(
      data: appDarkTheme,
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

/// Avatar (40 dp), bold display name with the verified badge, grey @handle,
/// and the shared [FollowButton]. A tap on the avatar or name opens the
/// profile. Follow is hidden on the viewer's own posts and with `graph` off.
class _AuthorRow extends StatelessWidget {
  const _AuthorRow({required this.post});

  final pb.Post post;

  void _openProfile(BuildContext context) {
    if (post.author.userId.isEmpty || isUnavailableUserId(post.author.userId)) {
      return;
    }
    context.push(AppRouter.profileByIdPath(post.author.userId));
  }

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
    final who = InkWell(
      onTap: isUnavailableUserId(author.userId)
          ? null
          : () => _openProfile(context),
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
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.onPhotoBackground,
                        ),
                      ),
                    ),
                    if (verified != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      VerifiedBadge(kind: verified),
                    ],
                    if (author.handle.isNotEmpty) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          '@${author.handle}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 15,
                            color: AppPhotoPanel.muted,
                          ),
                        ),
                      ),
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
        _FollowControl(author: author),
      ],
    );
  }
}

/// The shared [FollowButton] with a [RelationshipCubit] of its own. The
/// relationship comes from the graph cache; on a miss it is loaded, and the
/// pill is drawn only once it is known (a pill-sized gap meanwhile, so the
/// row does not jump). A failed load draws nothing.
class _FollowControl extends StatefulWidget {
  const _FollowControl({required this.author});

  final common.AuthorSnapshot author;

  @override
  State<_FollowControl> createState() => _FollowControlState();
}

class _FollowControlState extends State<_FollowControl> {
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
    return BlocProvider.value(value: cubit, child: const FollowButton());
  }
}

/// The post text, white 15/20, clamped to two lines with "Show more" (which
/// expands it in place). Nothing is drawn for empty text (the caller checks).
///
/// The phone footer passes [lead] (the author's name and badge, drawn before
/// the text on the same lines), the sizes of its widget spans
/// ([leadPlaceholders], for measuring) and its own [fontSize].
class _ClampedText extends StatefulWidget {
  const _ClampedText({
    required this.text,
    this.lead = const [],
    this.leadPlaceholders = const [],
    this.fontSize = 15,
  });

  final String text;
  final List<InlineSpan> lead;
  final List<PlaceholderDimensions> leadPlaceholders;
  final double fontSize;

  @override
  State<_ClampedText> createState() => _ClampedTextState();
}

class _ClampedTextState extends State<_ClampedText> {
  static const _lines = 2;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: widget.fontSize,
      height: 20 / widget.fontSize,
      color: AppColors.onPhotoBackground,
    );
    final lead = widget.lead;
    final span = TextSpan(
      style: style,
      children: [
        ...lead,
        TextSpan(text: widget.text),
      ],
    );
    Widget text({int? maxLines}) => lead.isEmpty
        ? Text(
            widget.text,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: style,
          )
        : Text.rich(
            span,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: lead.isEmpty ? TextSpan(text: widget.text, style: style) : span,
          maxLines: _lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        if (widget.leadPlaceholders.isNotEmpty) {
          painter.setPlaceholderDimensions(widget.leadPlaceholders);
        }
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
        ?.copyWith(fontSize: 15, color: AppPhotoPanel.muted);
    Widget icon(IconData data, String label, ReplyStart start) => IconButton(
      tooltip: label,
      icon: Icon(data, color: AppPhotoPanel.accent),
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

/// Whether [author]'s profile can be opened (a known, available user).
bool _canOpenProfile(common.AuthorSnapshot author) =>
    author.userId.isNotEmpty && !isUnavailableUserId(author.userId);

/// Follow is offered with `graph` on, for another available author.
bool _showsFollow(BuildContext context, common.AuthorSnapshot author) =>
    isFeatureEnabled(context, kFeatureGraph) &&
    _canOpenProfile(author) &&
    author.userId != context.read<OnboardingBloc>().state.myUserId;

/// The phone viewer's footer (screen 37 "Photo viewer"): black at 60 %,
/// padding 10/16/18. On top, while ALT is on, the photo's alt text in a navy
/// card; then the 32 dp avatar, "**Name** · caption" (two lines, "Show
/// more" opens the rest), Follow and the ALT chip; then reply, repost,
/// like, save and share spread evenly as white glyphs without counts. Taps
/// on the avatar or the name open the profile. It keeps the panel's 60 %
/// cap and scrolls inside it.
class _PhonePanel extends StatefulWidget {
  const _PhonePanel({
    required this.view,
    required this.engagement,
    required this.altText,
  });

  final pb.PostView view;
  final bool engagement;
  final String altText;

  @override
  State<_PhonePanel> createState() => _PhonePanelState();
}

class _PhonePanelState extends State<_PhonePanel> {
  final _nameTap = TapGestureRecognizer();

  /// ALT is on: the alt text card shows (for every photo that has one, as
  /// the pages turn).
  bool _altShown = false;

  @override
  void dispose() {
    _nameTap.dispose();
    super.dispose();
  }

  void _openProfile() {
    final author = widget.view.post.author;
    if (!_canOpenProfile(author)) return;
    context.push(AppRouter.profileByIdPath(author.userId));
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.view.post;
    final author = post.author;
    final name = author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final canOpen = _canOpenProfile(author);
    _nameTap.onTap = canOpen ? _openProfile : null;
    final alt = widget.altText.trim();
    final altShown = _altShown && alt.isNotEmpty;
    final caption = post.text.trim();
    const badge = AppIconSize.sm;
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final trailing = <Widget>[
      if (_showsFollow(context, author)) _FollowControl(author: author),
      if (alt.isNotEmpty)
        _AltChip(
          shown: altShown,
          onPressed: () => setState(() => _altShown = !_altShown),
        ),
    ];
    // Follow and ALT stay beside the caption while the text is near its
    // design size on a phone of usual width; otherwise they get a line of
    // their own (see below).
    final textScale =
        MediaQuery.textScalerOf(context).scale(AppPostsLayout.photoFooterText) /
        AppPostsLayout.photoFooterText;
    final stacked =
        trailing.isNotEmpty &&
        (textScale > AppPostsLayout.photoFooterInlineMaxScale ||
            MediaQuery.sizeOf(context).width <
                AppPostsLayout.photoFooterInlineMinWidth);
    return Theme(
      data: appDarkTheme,
      child: ColoredBox(
        color: AppPalette.photoScrim,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppPostsLayout.photoFooterPadH,
            AppPostsLayout.photoFooterPadTop,
            AppPostsLayout.photoFooterPadH,
            AppPostsLayout.photoFooterPadBottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(
                0,
                MediaQuery.sizeOf(context).height * kPhotoPanelMaxFraction -
                    AppPostsLayout.photoFooterPadTop -
                    AppPostsLayout.photoFooterPadBottom,
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (altShown) ...[
                    _AltCard(text: alt),
                    const SizedBox(height: AppPostsLayout.photoAltCardPadV),
                  ],
                  Row(
                    children: [
                      // Drawn 32 dp (the design), tapped as 48 dp.
                      AppTapArea(
                        child: Semantics(
                          link: canOpen,
                          label: 'Open profile of $name',
                          excludeSemantics: true,
                          onTap: canOpen ? _openProfile : null,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: canOpen ? _openProfile : null,
                            child: AppAvatar(
                              url: author.avatarUrl,
                              name: author.displayName,
                              radius: AppPostsLayout.photoFooterAvatar / 2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _ClampedText(
                          fontSize: AppPostsLayout.photoFooterText,
                          text: caption.isEmpty ? '' : ' · $caption',
                          lead: [
                            TextSpan(
                              text: name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                              recognizer: canOpen ? _nameTap : null,
                            ),
                            if (verified != null)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: AppSpacing.xs,
                                  ),
                                  child: VerifiedBadge(
                                    kind: verified,
                                    size: badge,
                                  ),
                                ),
                              ),
                          ],
                          leadPlaceholders: [
                            if (verified != null)
                              const PlaceholderDimensions(
                                size: Size(badge + AppSpacing.xs, badge),
                                alignment: PlaceholderAlignment.middle,
                              ),
                          ],
                        ),
                      ),
                      if (!stacked)
                        for (final control in trailing) ...[
                          const SizedBox(width: AppSpacing.sm),
                          control,
                        ],
                    ],
                  ),
                  // Large text or a narrow screen: Follow and ALT move under
                  // the caption, at the end, so the caption keeps its width.
                  if (stacked && trailing.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: trailing,
                      ),
                    ),
                  ],
                  if (widget.engagement) ...[
                    const SizedBox(
                      height: AppPostsLayout.photoFooterActionsGap,
                    ),
                    PostEngagementBar(
                      view: widget.view,
                      style: PostActionBarStyle.photoViewerPhone,
                      layout: PostActionBarLayout.spread,
                      iconSize: AppPhotoPanel.actionIcon,
                      showCounts: false,
                    ),
                  ],
                ],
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
class _AltChip extends StatelessWidget {
  const _AltChip({required this.shown, required this.onPressed});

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

/// "Alt text: …" in a navy card above the footer row (14/20, white).
class _AltCard extends StatelessWidget {
  const _AltCard({required this.text});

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

/// The phone viewer's "More options" (screen 37's … button in the header).
/// It holds what the phone footer has no room for: View post, and the reply
/// bar's starts (Reply when there is no action row; reply with a photo, a
/// GIF or an emoji), each behind the same flags as before.
class PhotoMoreMenu extends StatelessWidget {
  const PhotoMoreMenu({
    super.key,
    required this.view,
    required this.engagement,
    required this.onViewPost,
  });

  final pb.PostView view;

  /// The `engagement` flag: with it the footer's action row has Reply.
  final bool engagement;
  final VoidCallback onViewPost;

  @override
  Widget build(BuildContext context) {
    final postId = view.post.postId;
    final replies = photoRepliesAllowed(context, view);
    var photo = false;
    var gif = false;
    if (replies) {
      final posts = context.read<PostsRepository>();
      final pickers = ReplyPickers(
        mediaFlag: isFeatureEnabled(context, kFeatureMedia),
        gifFlag: isFeatureEnabled(context, kFeatureGif),
        mediaSub: posts.subFeatureEnabled(kPostsSubFeatureMedia),
        gifSub: posts.subFeatureEnabled(kFeatureGif),
      );
      photo = pickers.photo;
      gif = pickers.gif;
    }
    void reply(ReplyStart start) =>
        context.push(AppRouter.composeReplyPath(postId, start: start));
    final entries = <(String, Widget, VoidCallback)>[
      ('View post', const Icon(Icons.open_in_new), onViewPost),
      if (replies && !engagement)
        ('Reply', const DzIcon(DzIcons.reply), () => reply(ReplyStart.text)),
      if (photo)
        (
          'Reply with a photo',
          const Icon(Icons.image_outlined),
          () => reply(ReplyStart.photo),
        ),
      if (gif)
        (
          'Reply with a GIF',
          const Icon(Icons.gif_box_outlined),
          () => reply(ReplyStart.gif),
        ),
      if (replies)
        (
          'Reply with an emoji',
          const Icon(Icons.emoji_emotions_outlined),
          () => reply(ReplyStart.emoji),
        ),
    ];
    return Theme(
      data: appDarkTheme,
      child: PopupMenuButton<int>(
        tooltip: 'More options',
        onSelected: (i) => entries[i].$3(),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppPostsLayout.photoButton),
          foregroundColor: AppColors.onPhotoBackground,
        ),
        icon: const DzIcon(
          DzIcons.more,
          size: AppIconSize.md,
          color: AppColors.onPhotoBackground,
        ),
        itemBuilder: (_) => [
          for (var i = 0; i < entries.length; i++)
            PopupMenuItem<int>(
              value: i,
              child: Row(
                children: [
                  entries[i].$2,
                  const SizedBox(width: AppSpacing.smd),
                  Flexible(child: Text(entries[i].$1)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
