import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../primitives/feedback/app_spinner.dart';

/// How a [FollowPill] is painted.
enum FollowPillStyle {
  /// Follow / Follow back: a solid pill (pale on dark, near-black on light).
  filled,

  /// Following / Requested: an outline; on hover or press it reads
  /// [FollowPill.hoverLabel] in red.
  outlined,

  /// Unblock: a solid red pill.
  danger,
}

/// The Follow pill, for every follow control in the app.
///
/// 32dp tall (36dp when [large]) inside a 48dp hit target; the label wraps
/// the pill, which grows with the text size. A [busy] pill keeps its size and
/// shows a spinner in the label colour; one with a null [onPressed] that is
/// not busy is drawn at 50 %. [onDark] draws it as on the dark theme whatever
/// the theme is (the navy hero). [photoViewer] is X's photo viewer: a filled
/// pill is X's grey with white text, and the rest is drawn as [onDark].
///
/// It does not announce itself: wrap it in the caller's own [Semantics].
class FollowPill extends StatefulWidget {
  const FollowPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = FollowPillStyle.filled,
    this.hoverLabel,
    this.large = false,
    this.busy = false,
    this.onDark = false,
    this.photoViewer = false,
    this.homeSuggestion = false,
    this.exploreSuggestion = false,
    this.postDetail = false,
    this.articleReader = false,
    this.primary = false,
    this.expanded = false,
    this.height,
  });

  final String label;
  final VoidCallback? onPressed;
  final FollowPillStyle style;

  /// Shown (red) while the pointer is over the pill or it is pressed; only
  /// the [FollowPillStyle.outlined] style uses it.
  final String? hoverLabel;
  final bool large;
  final bool homeSuggestion;
  final bool exploreSuggestion;
  final bool postDetail;
  final bool articleReader;
  final bool busy;
  final bool onDark;

  /// X's photo viewer: a filled pill is [AppPhotoPanel.pill] with
  /// [AppColors.onPhotoBackground] text; the other styles are drawn as
  /// [onDark].
  final bool photoViewer;

  /// A filled pill in the brand teal, for the one main action of a page.
  final bool primary;

  /// Expands horizontally to fill its parent (paired action rows on Profile).
  final bool expanded;

  /// Optional explicit visual pill height (e.g., to match adjacent profile pills).
  final double? height;

  @override
  State<FollowPill> createState() => _FollowPillState();
}

class _FollowPillState extends State<FollowPill> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onPressed != null && !widget.busy;

  void _set({bool? hovered, bool? pressed}) {
    final h = hovered ?? _hovered;
    final p = pressed ?? _pressed;
    if (h == _hovered && p == _pressed) return;
    setState(() {
      _hovered = h;
      _pressed = p;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onDark = widget.onDark || widget.photoViewer;
    final dark = onDark || theme.brightness == Brightness.dark;
    final active = _enabled && (_hovered || _pressed);
    final reveal =
        widget.style == FollowPillStyle.outlined && widget.hoverLabel != null;
    final red = reveal && active;

    final Color fill;
    final Color ink;
    Color? border;
    switch (widget.style) {
      case FollowPillStyle.filled:
        fill = widget.primary
            ? AppPalette.tealElectric
            : widget.photoViewer
            ? AppPhotoPanel.pill
            : dark
            ? AppFollowButton.darkFill
            : widget.postDetail || widget.articleReader
            ? AppPostDetail.inkLight
            : widget.homeSuggestion || widget.exploreSuggestion
            ? AppPalette.navy
            : AppFollowButton.lightFill;
        ink = widget.primary
            ? AppPalette.navy
            : widget.photoViewer
            ? AppColors.onPhotoBackground
            : dark
            ? AppFollowButton.darkFillText
            : AppFollowButton.lightFillText;
      case FollowPillStyle.danger:
        fill = AppFollowButton.danger;
        ink = AppFollowButton.onDanger;
      case FollowPillStyle.outlined:
        if (red) {
          fill = AppFollowButton.dangerFill;
          ink = AppFollowButton.danger;
          border = AppFollowButton.dangerBorder;
        } else {
          fill =
              (widget.postDetail ||
                      widget.articleReader ||
                      widget.exploreSuggestion) &&
                  !dark
              ? AppPalette.white
              : Colors.transparent;
          ink = onDark
              ? AppPalette.pearl
              : widget.articleReader && !dark
              ? AppPostDetail.inkLight
              : theme.colorScheme.onSurface;
          border = widget.expanded && onDark
              ? AppFollowButton.darkOutline
              : dark
              ? AppFollowButton.darkBorder
              : widget.articleReader
              ? AppPostDetail.inkLight
              : widget.postDetail
              ? AppPostDetail.controlBorderLight
              : widget.exploreSuggestion
              ? AppPalette.navy
              : AppFollowButton.lightBorder;
        }
    }

    final fontSize = widget.articleReader
        ? AppArticleReader.followTextSize
        : widget.homeSuggestion || widget.postDetail || widget.exploreSuggestion
        ? 14.0
        : widget.large
        ? AppFollowButton.fontLarge
        : AppFollowButton.fontCompact;
    final text = red ? widget.hoverLabel! : widget.label;
    final label = Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        color: ink,
        fontFamily: widget.articleReader || widget.exploreSuggestion
            ? AppFonts.body
            : null,
        letterSpacing: widget.articleReader || widget.exploreSuggestion
            ? 0
            : null,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
      ),
    );
    // Busy keeps the label laid out (invisible) so the pill does not change
    // size, and draws the spinner over it.
    final Widget content = widget.busy
        ? Stack(
            alignment: Alignment.center,
            children: [
              Opacity(opacity: 0, child: ExcludeSemantics(child: label)),
              AppSpinner(size: AppFollowButton.spinner, color: ink),
            ],
          )
        : label;

    final pill = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: widget.expanded
            ? double.infinity
            : widget.articleReader
            ? 0
            : AppFollowButton.minWidth,
        minHeight:
            widget.height ??
            (widget.articleReader
                ? AppArticleReader.followHeight
                : widget.large
                ? AppFollowButton.heightLarge
                : AppFollowButton.heightCompact),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: border == null
              ? null
              : Border.all(
                  color: border,
                  width: widget.expanded && onDark
                      ? 1.5
                      : AppFollowButton.borderWidth,
                ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.articleReader
                ? AppArticleReader.followPadding
                : widget.postDetail
                ? 16
                : widget.exploreSuggestion
                ? 17
                : widget.homeSuggestion
                ? 18
                : AppFollowButton.paddingH,
          ),
          child: Center(
            widthFactor: widget.expanded ? null : 1,
            heightFactor: 1,
            child: content,
          ),
        ),
      ),
    );

    // The keyboard focus ring: 2dp wide, 2dp clear of the pill, following its
    // radius. It paints outside the pill (inside the 48dp box) and never
    // changes the layout.
    const ringGap = AppFollowButton.focusRingGap;
    const ringWidth = AppFollowButton.focusRingWidth;
    final ringed = Stack(
      clipBehavior: Clip.none,
      children: [
        pill,
        if (_focused)
          Positioned(
            left: -(ringGap + ringWidth),
            top: -(ringGap + ringWidth),
            right: -(ringGap + ringWidth),
            bottom: -(ringGap + ringWidth),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: theme.colorScheme.primary,
                    width: ringWidth,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    final target = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: widget.expanded ? double.infinity : AppSpacing.minTapTarget,
        minHeight: widget.articleReader
            ? AppArticleReader.avatarSize
            : AppSpacing.minTapTarget,
      ),
      child: Center(
        widthFactor: widget.expanded ? null : 1,
        heightFactor: 1,
        child: ringed,
      ),
    );

    return Opacity(
      opacity: _enabled || widget.busy ? 1 : AppFollowButton.disabledOpacity,
      child: FocusableActionDetector(
        enabled: _enabled,
        onShowFocusHighlight: (v) {
          if (v != _focused) setState(() => _focused = v);
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: (_) => _set(hovered: true),
          onExit: (_) => _set(hovered: false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: _enabled ? (_) => _set(pressed: true) : null,
            onTapUp: (_) => _set(pressed: false),
            onTapCancel: () => _set(pressed: false),
            onTap: _enabled ? widget.onPressed : null,
            child: target,
          ),
        ),
      ),
    );
  }
}
