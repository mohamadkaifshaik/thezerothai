import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../features/stories/domain/full_story_action.dart';
import '../../../../features/stories/presentation/widgets/full_story_action_button.dart';
import '../../../format/view_count.dart';
import '../../primitives/buttons/app_ink_well.dart';
import '../menus/post_share_menu.dart';
import 'post_keyboard_actions.dart';
import 'post_views_stat.dart';

/// Engagement callbacks for [PostActionBar]. Each one should add an event to
/// the owning bloc (e.g. `context.read<TimelineBloc>().add(...)`); the bar
/// itself holds no state. A null callback disables that action.
class PostActions {
  const PostActions({
    this.onReply,
    this.onRepost,
    this.onRepostFrom,
    this.onLike,
    this.onBookmark,
    this.onShare,
    this.onShareAt,
  });

  final VoidCallback? onReply;
  final VoidCallback? onRepost;

  /// Like [onRepost], with the Repost button's context, so the tablet layout
  /// can hang its menu from the button. Takes precedence over [onRepost].
  final ValueChanged<BuildContext>? onRepostFrom;
  final VoidCallback? onLike;
  final VoidCallback? onBookmark;
  final VoidCallback? onShare;

  /// Like [onShare], with the Share button's global rect, so a menu can open
  /// at the button wherever it sits in the row. Takes precedence over
  /// [onShare].
  final ValueChanged<Rect>? onShareAt;
}

/// Selects the action colours used on cards and on the dark media panel.
///
/// * [photoViewer]: the dark media panel (grey idle glyphs).
/// * [photoViewerWide]: the row under the photo on tablets and desktop: the
///   same with white idle glyphs and counts.
enum PostActionBarStyle { feed, photoViewer, photoViewerWide }

/// How the actions sit in the row. The order is the artboards' on every
/// width: reply, repost, like, save, share (then the views stat).
///
/// * [compact]: a post in a list, at every width. Reply, repost and like at
///   the leading edge, each as wide as its content (10 + glyph [+ 5 +
///   count] + 10) and 44 tall, then the free space, then save and share in
///   44 x 44 boxes at the trailing edge. The row hangs 10 dp into the gutter
///   on each side (`margin: 0 -10px`), so the reply glyph lines up with the
///   text. Every action's tap area is 48 dp (`AppTapArea`).
/// * [spread]: DzPost and ZPhotoViewer. Every action in a 48 dp box, spread
///   evenly across the width.
/// * [distributed]: an opened post: 48 dp boxes, the first at the leading
///   edge, the last at the trailing edge, the free space shared between them.
/// * [article]: under an article: as [distributed], like first.
/// * [conversation]: a row of its conversation: the same shares, never wider
///   than [kConversationActionsMax], in [compact]'s 44 dp boxes. The reply
///   glyph lines up with the text, and an action stands in the same place in
///   every row, with a short count or none.
enum PostActionBarLayout { compact, spread, distributed, article, conversation }

/// The widest a conversation row's actions grow.
const kConversationActionsMax = 460.0;

/// The post actions as the Dz artboards draw them: stroke icons (reply,
/// repost, like, save, share, and Full Story before save; `DzIcons`), 13/600 tabular counts, 44 dp boxes
/// with 48 dp tap areas (48 dp boxes in [PostActionBarLayout.spread] and
/// [PostActionBarLayout.distributed]), a press shrink and a short pop when
/// like, repost or save switch on (none under the platform's reduce-motion
/// setting). Large text or a narrow width flows onto another line.
///
/// One widget for the feed card, the opened post, a thread row and the photo
/// viewer's bottom bar: pick the look with [layout], [style], [iconSize] and
/// [showCounts].
class PostActionBar extends StatelessWidget {
  const PostActionBar({
    super.key,
    required this.actions,
    this.replyCount = 0,
    this.repostCount = 0,
    this.likeCount = 0,
    this.shareCount = 0,
    this.viewCount,
    this.viewsIcon = kPostViewsIcon,
    this.liked = false,
    this.reposted = false,
    this.bookmarked = false,
    this.showDisabled = true,
    this.replyDisabledHint,
    this.iconSize = AppIconSize.postAction,
    this.style = PostActionBarStyle.feed,
    this.layout = PostActionBarLayout.compact,
    this.showCounts = true,
    this.fullStory,
  });

  /// The Full Story button, before Save; null draws none. A row too narrow for
  /// its words shortens them, and gives up the views stat, before it wraps.
  final FullStoryAction? fullStory;

  /// The look; see [PostActionBarStyle].
  final PostActionBarStyle style;

  /// Where the actions sit; see [PostActionBarLayout].
  final PostActionBarLayout layout;

  /// Draw the reply, repost, like and share counts. The opened post turns
  /// this off when the screen shows its own "4 Replies 0 Reposts" line.
  final bool showCounts;

  final PostActions actions;
  final int replyCount;
  final int repostCount;
  final int likeCount;

  /// The share count drawn beside the Share glyph; 0 draws none. The caller
  /// passes it only while the `share_count` flag is on for the viewer.
  final int shareCount;

  /// The views drawn as a read-only stat after the actions; null draws none. The
  /// caller passes it only when the server set `view_count` and `post_views`
  /// is on for the viewer.
  final int? viewCount;

  /// The views glyph; [kPostViewsIcon] unless a comparison asks for another.
  final DzIconData viewsIcon;
  final bool liked;
  final bool reposted;

  /// Bookmark is filled and accent-coloured, and announced as `selected`.
  final bool bookmarked;

  /// Show an action whose callback is null (greyed out). False hides it, so
  /// a bar can offer only what the caller's flags allow (no Share without a
  /// share link scope, no Reply while replies are off).
  final bool showDisabled;

  /// When set, Reply is shown disabled whatever [showDisabled] says, and
  /// announced and tooltipped with this text (the viewer may not reply to
  /// this post). It is advisory: it never says why.
  final String? replyDisabledHint;

  /// Glyph size; the tap box stays.
  final double iconSize;

  bool _shows(VoidCallback? callback) => showDisabled || callback != null;

  @override
  Widget build(BuildContext context) {
    // The keyboard's l / r / b on a selected feed row run these same actions.
    PostKeyboardActionsScope.maybeSlotOf(context)?.actions = actions;
    final colors = context.appColors;
    final viewer = style != PostActionBarStyle.feed;
    final spread = layout == PostActionBarLayout.spread;
    final conversation = layout == PostActionBarLayout.conversation;
    final idle = style == PostActionBarStyle.photoViewerWide
        ? AppColors.onPhotoBackground
        : viewer
        ? AppPhotoPanel.muted
        // Quiet on a post's page, where the words lead.
        : layout == PostActionBarLayout.compact
        ? colors.text2
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final compact = layout == PostActionBarLayout.compact;
    final target = compact || conversation
        ? AppIconSize.actionTarget
        : AppIconSize.actionTargetSpread;
    // Compact: reply, repost and like are as wide as their content; save
    // and share are square boxes. In a conversation they are at least as wide
    // as one with a single digit.
    final story = fullStory;
    final countedWidth = compact
        ? 0.0
        // Six actions share a reply's width: the boxes give up the room kept
        // for a digit.
        : conversation && story == null
        ? _conversationActionMin
        : target;
    final weight = viewer
        ? AppTypeTokens.weightBody
        : AppTypeTokens.weightLabel;
    int? shown(int count) => showCounts ? count : null;

    final counted = <Widget>[
      if (_shows(actions.onReply) || replyDisabledHint != null)
        _ActionButton(
          icon: DzIcons.reply,
          iconSize: iconSize,
          target: target,
          minWidth: countedWidth,
          idleColor: idle,
          countWeight: weight,
          label: 'Reply',
          count: shown(replyCount),
          alignStart: conversation,
          onPressed: actions.onReply,
          disabledHint: actions.onReply == null ? replyDisabledHint : null,
        ),
      if (_shows(actions.onRepost) || actions.onRepostFrom != null)
        Builder(
          builder: (buttonContext) => _ActionButton(
            icon: DzIcons.repost,
            // The design draws the reposted arrows heavier (2.2).
            strokeWidth: reposted ? 2.2 : null,
            iconSize: iconSize,
            target: target,
            minWidth: countedWidth,
            idleColor: idle,
            countWeight: weight,
            label: reposted ? 'Undo repost' : 'Repost',
            count: shown(repostCount),
            alignStart: conversation,
            active: reposted,
            activeColor: viewer ? AppEngagement.reposted : colors.repost,
            onPressed: actions.onRepostFrom != null
                ? () => actions.onRepostFrom!(buttonContext)
                : actions.onRepost,
          ),
        ),
      if (_shows(actions.onLike))
        _ActionButton(
          icon: DzIcons.like,
          iconSize: iconSize,
          target: target,
          minWidth: countedWidth,
          idleColor: idle,
          countWeight: weight,
          label: liked ? 'Unlike' : 'Like',
          count: shown(likeCount),
          alignStart: conversation,
          active: liked,
          fillsWhenActive: true,
          activeColor: viewer ? AppEngagement.liked : colors.like,
          onPressed: actions.onLike,
        ),
    ];
    // Offered only with a callback (never as a disabled placeholder).
    final saved = actions.onBookmark == null
        ? null
        : _ActionButton(
            icon: DzIcons.save,
            iconSize: iconSize,
            target: target,
            minWidth: conversation ? countedWidth : target,
            alignStart: conversation,
            idleColor: idle,
            countWeight: weight,
            label: bookmarked ? 'Saved' : 'Save',
            active: bookmarked,
            fillsWhenActive: true,
            activeColor: viewer ? AppEngagement.bookmarked : colors.bookmark,
            onPressed: actions.onBookmark,
          );
    final shareShown =
        showDisabled || actions.onShare != null || actions.onShareAt != null;
    final share = !shareShown
        ? null
        : Builder(
            builder: (buttonContext) => _ActionButton(
              icon: DzIcons.share,
              iconSize: iconSize,
              target: target,
              minWidth: conversation ? countedWidth : target,
              alignStart: conversation,
              idleColor: idle,
              countWeight: weight,
              label: 'Share',
              count: shown(shareCount),
              onPressed: actions.onShareAt != null
                  ? () => actions.onShareAt!(targetRectOf(buttonContext))
                  : actions.onShare,
            ),
          );
    final views = viewCount == null
        ? null
        : Center(
            // As wide as the stat: in a Wrap a plain Center would take the
            // whole line.
            widthFactor: 1,
            child: PostViewsStat(
              count: viewCount!,
              iconSize: iconSize,
              icon: viewsIcon,
              color: viewer ? idle : null,
            ),
          );
    final leading = layout == PostActionBarLayout.article && counted.isNotEmpty
        ? [counted.last, ...counted.take(counted.length - 1)]
        : counted;
    // Full Story opens the group, and views stay a read-only stat after it.
    // [room] is the row's width, unbounded when it is not known.
    List<Widget> trailingIn(double room) {
      if (story == null) return [?saved, ?share, ?views];
      final fit = _fitStory(
        context,
        story: story,
        room: room,
        target: target,
        glyph: iconSize,
        others: [
          if (_shows(actions.onReply) || replyDisabledHint != null)
            (shown(replyCount), countedWidth),
          if (_shows(actions.onRepost) || actions.onRepostFrom != null)
            (shown(repostCount), countedWidth),
          if (_shows(actions.onLike)) (shown(likeCount), countedWidth),
          if (saved != null) (null, target),
          if (share != null) (shown(shareCount), target),
        ],
        views: views == null ? null : viewCount,
        weight: weight,
      );
      return [
        FullStoryActionButton(
          action: story,
          label: fit.label,
          iconSize: iconSize,
          target: target,
          idleColor: idle,
        ),
        ?saved,
        ?share,
        if (fit.keepViews) ?views,
      ];
    }

    if (leading.isEmpty && trailingIn(double.infinity).isEmpty) {
      return const SizedBox.shrink();
    }

    // A painted icon sits in a scrolling list: give the row its own layer so
    // a like animation repaints this row only.
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.hasBoundedWidth) {
            return Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [...leading, ...trailingIn(double.infinity)],
            );
          }
          const bleed = 2 * AppIconSize.actionSidePadding;
          if (conversation) {
            final room =
                math.min(constraints.maxWidth, kConversationActionsMax) + bleed;
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: kConversationActionsMax,
                ),
                child: AppTapArea.bleed(
                  bleed: AppIconSize.actionSidePadding,
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [...leading, ...trailingIn(room)],
                    ),
                  ),
                ),
              ),
            );
          }
          if (!compact) {
            // One line laid out like a Row when the boxes fit, else it flows
            // onto another line instead of overflowing (wide counts, large
            // text). The full width, so a single line spreads across it.
            return SizedBox(
              width: constraints.maxWidth,
              child: Wrap(
                // Spread: half a gap at each edge (DzPost `space-around`).
                // Distributed: the first and last boxes on the edges.
                alignment: spread
                    ? WrapAlignment.spaceAround
                    : WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [...leading, ...trailingIn(constraints.maxWidth)],
              ),
            );
          }
          // Compact: the leading actions take what the trailing ones leave
          // and flow onto another line only when the width or the text
          // leaves no room. The row hangs into the gutter by the actions'
          // side padding (DzHome `margin: 0 -10px`), and grows its own tap
          // area to 48 dp so the actions' rings can be reached.
          return AppTapArea.bleed(
            bleed: AppIconSize.actionSidePadding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: leading,
                  ),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: trailingIn(constraints.maxWidth + bleed),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The widest Full Story label that leaves the row on one line with [others]
/// (each a count or null, and its least width) and the [views] stat; the views
/// go first when not even the glyph fits beside them.
({FullStoryLabel label, bool keepViews}) _fitStory(
  BuildContext context, {
  required FullStoryAction story,
  required double room,
  required double target,
  required double glyph,
  required List<(int?, double)> others,
  required int? views,
  required FontWeight weight,
}) {
  if (room.isInfinite) return (label: FullStoryLabel.full, keepViews: true);
  final theme = Theme.of(context);
  double textWidth(int count, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: formatCompactCount(count), style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  final countStyle = AppTextStyles.dzCount(theme).copyWith(fontWeight: weight);
  var free = room;
  for (final (count, least) in others) {
    final counted = (count ?? 0) > 0
        ? AppIconSize.actionCountGap + textWidth(count!, countStyle)
        : 0;
    free -= math.max(
      least,
      2 * AppIconSize.actionSidePadding + glyph + counted,
    );
  }
  final viewsWidth = views == null
      ? 0.0
      : glyph +
            AppSpacing.actionGap +
            textWidth(
              views,
              theme.textTheme.bodySmall?.copyWith(
                fontWeight: AppTypeTokens.weightLabel,
              ),
            );
  for (final keepViews in [true, false]) {
    for (final label in FullStoryLabel.values) {
      final width = FullStoryActionButton.widthOf(
        context,
        state: story.state,
        label: label,
        target: target,
      );
      if (width <= free - (keepViews ? viewsWidth : 0)) {
        return (label: label, keepViews: keepViews);
      }
    }
  }
  return (label: FullStoryLabel.icon, keepViews: false);
}

/// A counted action of a conversation row with one digit: side padding,
/// glyph, gap, digit, side padding.
const _conversationActionMin = 54.0;

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.iconSize,
    required this.target,
    required this.minWidth,
    required this.label,
    required this.onPressed,
    this.count,
    this.alignStart = false,
    this.active = false,
    this.fillsWhenActive = false,
    this.strokeWidth,
    this.activeColor,
    this.disabledHint,
    this.idleColor,
    this.countWeight = AppTypeTokens.weightLabel,
  });

  /// The count's weight: 600 in the feed (`13/600`), 400 in the photo viewer.
  final FontWeight countWeight;

  /// The colour when not active (text2, or the photo viewer's grey).
  final Color? idleColor;

  final DzIconData icon;
  final double iconSize;

  /// Drawn box height (44, or 48 in the spread and distributed rows); the
  /// tap area is at least AppSpacing.minTapTarget either way.
  final double target;

  /// Least drawn width: 0 for a compact counted action (content width),
  /// else the box.
  final double minWidth;
  final String label;
  final int? count;

  /// The glyph at the box's start when [minWidth] is wider than the content.
  final bool alignStart;
  final bool active;

  /// Like and save fill their glyph when on; repost only recolours.
  final bool fillsWhenActive;

  /// Overrides the icon's stroke width (on the 24 grid).
  final double? strokeWidth;
  final Color? activeColor;
  final VoidCallback? onPressed;

  /// Why-less explanation of a deliberately disabled button: a semantics
  /// hint (and `enabled: false`) plus a tooltip (long press / hover).
  final String? disabledHint;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton>
    with SingleTickerProviderStateMixin {
  /// Fill and pop length (design: about 150-200 ms).
  static const _duration = Duration(milliseconds: 180);
  static const _pressedScale = 0.88;

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: _duration,
  );
  late final Animation<double> _popScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.25,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.25,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 60,
    ),
  ]).animate(_pop);
  bool _pressed = false;
  int _lastCount = 0;
  bool _countIncreased = true;

  @override
  void initState() {
    super.initState();
    _lastCount = widget.count ?? 0;
  }

  @override
  void didUpdateWidget(_ActionButton old) {
    super.didUpdateWidget(old);
    final nextCount = widget.count ?? 0;
    if (nextCount != _lastCount) {
      _countIncreased = nextCount >= _lastCount;
      _lastCount = nextCount;
    }
    if (widget.active &&
        !old.active &&
        !MediaQuery.disableAnimationsOf(context)) {
      _pop.forward(from: 0);
    }
  }

  void _handleTap() {
    final cb = widget.onPressed;
    if (cb == null) return;
    unawaited(HapticFeedback.lightImpact());
    cb();
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final active = widget.active;
    final color = widget.disabledHint != null
        ? theme.disabledColor
        : active
        ? widget.activeColor ?? theme.colorScheme.primary
        : widget.idleColor ?? context.appColors.text2;
    final shown = widget.count ?? 0;
    final button = Semantics(
      button: true,
      selected: active,
      enabled: widget.onPressed != null,
      hint: widget.disabledHint,
      label: shown > 0 ? '${widget.label}, $shown' : widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: AppInkResponse(
        onTap: widget.onPressed == null ? null : _handleTap,
        onHighlightChanged: (down) {
          if (down != _pressed) setState(() => _pressed = down);
        },
        radius: AppSpacing.lg,
        // No ripple or pressed circle behind the glyph (owner, 2026-11-13).
        // The press shrinks the glyph a little, and the toggle's pop and
        // fill are the state feedback. A faint hover stays for pointers and
        // the focus highlight for the keyboard.
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.minWidth,
            minHeight: widget.target,
          ),
          child: Align(
            alignment: widget.alignStart
                ? AlignmentDirectional.centerStart
                : Alignment.center,
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppIconSize.actionSidePadding,
              ),
              child: AnimatedScale(
                scale: _pressed && widget.onPressed != null ? _pressedScale : 1,
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 80),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _popScale,
                      builder: (context, child) =>
                          Transform.scale(scale: _popScale.value, child: child),
                      child: DzIcon(
                        widget.icon,
                        size: widget.iconSize,
                        color: color,
                        fill: active && widget.fillsWhenActive ? 1 : 0,
                        fillDuration: reduce ? Duration.zero : _duration,
                        strokeWidth: widget.strokeWidth,
                      ),
                    ),
                    if (shown > 0)
                      const SizedBox(width: AppIconSize.actionCountGap),
                    if (shown > 0)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedSwitcher(
                            duration: reduce
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) {
                              if (reduce) return child;
                              final dy = _countIncreased ? 0.35 : -0.35;
                              final incoming =
                                  child.key == ValueKey<int>(shown);
                              final offset = Tween<Offset>(
                                begin: Offset(0, incoming ? dy : -dy),
                                end: Offset.zero,
                              ).animate(animation);
                              return ClipRect(
                                child: SlideTransition(
                                  position: offset,
                                  child: FadeTransition(
                                    opacity: animation,
                                    child: child,
                                  ),
                                ),
                              );
                            },
                            child: Text(
                              formatCompactCount(shown),
                              key: ValueKey<int>(shown),
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: AppTextStyles.dzCount(theme).copyWith(
                                color: color,
                                fontWeight: widget.countWeight,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final hint = widget.disabledHint;
    // The drawn box stays at the design size; the tap area (and the
    // accessibility node) grows to 48 dp around it.
    return AppTapArea(
      child: hint == null
          ? button
          : Tooltip(message: hint, excludeFromSemantics: true, child: button),
    );
  }
}
