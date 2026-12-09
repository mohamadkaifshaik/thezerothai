part of 'post_card.dart';

/// The display name, then the verified and protected badges. In a row
/// aligned on the text baseline ([onBaseline]) the badges sit on the middle
/// of the name's line, as in the rows aligned on their centres.
List<Widget> _nameWithBadges(
  ThemeData theme, {
  required String displayName,
  required VerifiedKind? verified,
  required bool protected,
  TextStyle? style,
  bool onBaseline = false,
}) {
  final nameStyle = style ?? theme.textTheme.titleSmall;
  Widget badge(Widget glyph) =>
      onBaseline ? _CentredOnLine(style: nameStyle, child: glyph) : glyph;
  return [
    Flexible(
      child: Text(
        displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: nameStyle,
      ),
    ),
    if (verified != null) ...[
      const SizedBox(width: AppSpacing.xs),
      badge(VerifiedBadge(kind: verified)),
    ],
    if (protected) ...[
      const SizedBox(width: AppSpacing.xs),
      badge(const ProtectedBadge()),
    ],
  ];
}

/// Gives a badge the baseline that centres it on a line of [style] text, for
/// a row aligned on the text baseline. An icon's own baseline is the bottom
/// of its glyph, which sat the tick above the name.
class _CentredOnLine extends StatelessWidget {
  const _CentredOnLine({required this.style, required this.child});

  final TextStyle? style;
  final Widget child;

  @override
  Widget build(BuildContext context) => _CentredOnLineBox(
    style: DefaultTextStyle.of(context).style.merge(style),
    textScaler: MediaQuery.textScalerOf(context),
    child: child,
  );
}

class _CentredOnLineBox extends SingleChildRenderObjectWidget {
  const _CentredOnLineBox({
    required this.style,
    required this.textScaler,
    required super.child,
  });

  final TextStyle style;
  final TextScaler textScaler;

  @override
  _RenderCentredOnLine createRenderObject(BuildContext context) =>
      _RenderCentredOnLine(style, textScaler);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCentredOnLine renderObject,
  ) {
    renderObject
      ..style = style
      ..textScaler = textScaler;
  }
}

class _RenderCentredOnLine extends RenderProxyBox {
  _RenderCentredOnLine(this._style, this._textScaler);

  TextStyle _style;
  set style(TextStyle value) {
    if (value == _style) return;
    _style = value;
    _line = null;
    markNeedsLayout();
  }

  TextScaler _textScaler;
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    _line = null;
    markNeedsLayout();
  }

  /// The line's height and its baseline from the top.
  ({double height, double baseline})? _line;

  ({double height, double baseline}) get _metrics => _line ??= () {
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: _style),
      textDirection: TextDirection.ltr,
      textScaler: _textScaler,
    )..layout();
    final line = (
      height: painter.height,
      baseline: painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      ),
    );
    painter.dispose();
    return line;
  }();

  double _baselineFor(double height) =>
      _metrics.baseline - _metrics.height / 2 + height / 2;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _baselineFor(size.height);

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _baselineFor(getDryLayout(constraints).height);
}

/// The opened post's author: the name (and badges) over the handle, with no
/// relative time (the full time sits under the post).
class _FocalAuthorLines extends StatelessWidget {
  const _FocalAuthorLines({
    required this.displayName,
    required this.handle,
    required this.verified,
    required this.protected,
  });

  final String displayName;
  final String? handle;
  final VerifiedKind? verified;
  final bool protected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: _nameWithBadges(
            theme,
            displayName: displayName,
            verified: verified,
            protected: protected,
            // The PostDetail designs' 16 sp name.
            style: theme.textTheme.titleSmall?.copyWith(fontSize: 16),
          ),
        ),
        if (handle != null)
          Text(
            '@$handle',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.dzSubtitle(theme),
          ),
      ],
    );
  }
}

class _AuthorLine extends StatelessWidget {
  const _AuthorLine({
    required this.displayName,
    required this.handle,
    required this.verified,
    required this.time,
    required this.homeReferenceStyle,
    this.replyReferenceStyle = false,
    this.threadReferenceStyle = false,
    this.threadAuthor = false,
    this.threadReply = false,
    this.protected = false,
  });

  /// A reply in the phone thread (screen 41): the "Author" tag in the
  /// design's teal pair.
  final bool threadReply;

  final String displayName;
  final String? handle;
  final VerifiedKind? verified;
  final bool protected;
  final String time;
  final bool homeReferenceStyle;
  final bool replyReferenceStyle;
  final bool threadReferenceStyle;
  final bool threadAuthor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final lightThread =
        threadReferenceStyle && theme.brightness == Brightness.light;
    final threadStyle = AppTextStyles.dzBody(theme).copyWith(
      height: 19 / 15,
      letterSpacing: 0,
      color: lightThread ? AppPostDetail.inkLight : null,
    );
    final metaStyle = threadReferenceStyle
        ? threadStyle.copyWith(
            color: lightThread ? AppPostDetail.mutedLight : muted,
          )
        : homeReferenceStyle || replyReferenceStyle
        ? AppTextStyles.dzBody(theme).copyWith(color: muted)
        : theme.textTheme.bodyMedium?.copyWith(color: muted);
    return Row(
      crossAxisAlignment: homeReferenceStyle || replyReferenceStyle
          ? CrossAxisAlignment.baseline
          : CrossAxisAlignment.center,
      textBaseline: TextBaseline.alphabetic,
      children: [
        ..._nameWithBadges(
          theme,
          displayName: displayName,
          verified: verified,
          protected: protected,
          onBaseline: homeReferenceStyle || replyReferenceStyle,
          style: threadReferenceStyle
              ? threadStyle.copyWith(fontWeight: FontWeight.w700)
              : replyReferenceStyle
              ? AppTextStyles.dzBody(theme)
                    .copyWith(fontWeight: FontWeight.w700)
              : null,
        ),
        if (threadAuthor)
          Container(
            margin: const EdgeInsetsDirectional.only(start: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.light
                  ? (threadReply
                        ? AppThread.authorFill
                        : AppPostDetail.authorFillLight)
                  : theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(threadReply ? 5 : 4),
            ),
            child: Text(
              'Author',
              style: AppTextStyles.dzMeta(theme).copyWith(
                fontSize: 11,
                fontWeight: threadReply ? FontWeight.w800 : FontWeight.w700,
                color: theme.brightness == Brightness.light
                    ? (threadReply
                          ? AppPalette.tealText
                          : AppPostDetail.authorInkLight)
                    : theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        if ((replyReferenceStyle || threadReferenceStyle) &&
            (handle != null || time.isNotEmpty)) ...[
          SizedBox(width: threadReferenceStyle ? 6 : AppSpacing.xs),
          Flexible(
            child: Text(
              [
                if (handle != null) '@$handle',
                if (time.isNotEmpty) time,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ] else if (handle != null) ...[
          SizedBox(width: homeReferenceStyle ? 6 : AppSpacing.xs),
          Flexible(
            child: Text(
              '@$handle',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ],
        if (!replyReferenceStyle &&
            !threadReferenceStyle &&
            time.isNotEmpty) ...[
          Text(' · ', style: metaStyle),
          Text(time, maxLines: 1, style: metaStyle),
        ],
      ],
    );
  }
}
