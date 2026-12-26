part of 'post_card.dart';

/// Marks what matches [pattern] in the text of the posts below it (the search
/// results).
class PostHighlight extends InheritedWidget {
  const PostHighlight({super.key, required this.pattern, required super.child});

  final Pattern pattern;

  static ({Pattern pattern, Color fill, Color ink})? _of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PostHighlight>();
    if (scope == null) return null;
    final theme = Theme.of(context);
    return (
      pattern: scope.pattern,
      fill: context.appColors.tealTint,
      ink: theme.brightness == Brightness.light
          ? AppPalette.tealText
          : theme.colorScheme.onPrimaryContainer,
    );
  }

  @override
  bool updateShouldNotify(PostHighlight old) => pattern != old.pattern;
}

/// The post body: [parsePostText] spans as tappable `TextSpan`s. Owns the
/// gesture recognizers (disposed with the widget) and re-parses only when
/// the text or mentions change.
class PostRichText extends StatefulWidget {
  const PostRichText({
    super.key,
    required this.text,
    required this.mentions,
    required this.onOpenLink,
    required this.onOpenMention,
    required this.onHashtagTap,
    this.hashtagSearch = false,
    this.style,
    this.maxLines,
    this.inlineShowMore = false,
    this.homeReferenceStyle = false,
  });

  /// Clamp the text to this many lines with a "Show more" control when it is
  /// longer; null shows all of it (the post detail view).
  final int? maxLines;

  /// Put "... Show more" at the end of the last allowed line (the text is cut
  /// so the two fit) instead of on a row of its own below. Used for a post
  /// with media, where the text stays at two lines and the picture follows.
  final bool inlineShowMore;
  final bool homeReferenceStyle;

  final String text;
  final List<pb.Mention> mentions;
  final TextStyle? style;
  final void Function(Uri uri) onOpenLink;
  final void Function(String userId, String handle) onOpenMention;

  /// Called with the tag body (no `#`, as written) when a hashtag is tapped.
  final void Function(String tag) onHashtagTap;

  /// Hashtags open search: the span reads as a link "Search #tag". Off
  /// (no `search`), a hashtag is plain text.
  final bool hashtagSearch;

  @override
  State<PostRichText> createState() => _PostRichTextState();
}

class _PostRichTextState extends State<PostRichText> {
  late List<PostSpan> _spans;
  bool _expanded = false;

  /// One recognizer per tappable span, index-aligned with [_spans] (null for
  /// plain text). Built with the spans, not in build: a rebuild during a press
  /// (the minute tick, a counter merge, a relayout) used to dispose the
  /// recognizer tracking the pointer, and the tap was lost (audit L15).
  List<TapGestureRecognizer?> _recognizers = const [];
  _RichTextLayoutKey? _layoutKey;
  bool _cachedOverflows = false;
  int _cachedCutCount = 0;
  double _cachedInlineHeight = 0;
  Rect _cachedTarget = Rect.zero;

  @override
  void initState() {
    super.initState();
    _spans = parsePostText(widget.text, widget.mentions);
    _buildRecognizers();
  }

  @override
  void didUpdateWidget(PostRichText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text ||
        !_sameMentions(old.mentions, widget.mentions)) {
      _spans = parsePostText(widget.text, widget.mentions);
      _expanded = false;
      _buildRecognizers();
    }
  }

  /// The callbacks read [widget] when tapped, so a new parent callback needs
  /// no new recognizer; only new spans do.
  void _buildRecognizers() {
    _disposeRecognizers();
    _recognizers = [
      for (final span in _spans)
        switch (span.kind) {
          PostSpanKind.plain => null,
          PostSpanKind.link => _tap(() => widget.onOpenLink(span.url!)),
          PostSpanKind.mention => _tap(
            () => widget.onOpenMention(span.userId!, span.handle!),
          ),
          PostSpanKind.hashtag => _tap(
            () => widget.onHashtagTap(span.text.substring(1)),
          ),
        },
    ];
  }

  bool _sameMentions(List<pb.Mention> a, List<pb.Mention> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].handle != b[i].handle || a[i].userId != b[i].userId) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r?.dispose();
    }
    _recognizers = const [];
  }

  TapGestureRecognizer _tap(VoidCallback onTap) =>
      TapGestureRecognizer()..onTap = onTap;

  @override
  Widget build(BuildContext context) {
    // Mentions, hashtags and links are small accent text: the contrast-safe
    // accent text colour (darker blue on light), not the fill accent.
    final accentText = context.appColors.accentText;
    final tappableStyle = TextStyle(
      color: accentText,
      fontWeight: widget.homeReferenceStyle ? FontWeight.w600 : null,
    );
    final linkStyle = tappableStyle.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: accentText,
    );

    final parts = <TextSpan>[
      for (final (i, span) in _spans.indexed)
        switch (span.kind) {
          PostSpanKind.plain => TextSpan(text: span.text),
          PostSpanKind.link => TextSpan(
            text: span.text,
            style: linkStyle,
            semanticsLabel: 'Link: ${span.text}',
            recognizer: _recognizers[i],
          ),
          PostSpanKind.mention => TextSpan(
            text: span.text,
            style: tappableStyle,
            semanticsLabel: 'Mention ${span.text}',
            recognizer: _recognizers[i],
          ),
          // Without search a hashtag has nowhere to go: plain text.
          PostSpanKind.hashtag when !widget.hashtagSearch => TextSpan(
            text: span.text,
          ),
          PostSpanKind.hashtag => TextSpan(
            text: span.text,
            style: tappableStyle,
            semanticsLabel: 'Search ${span.text}',
            recognizer: _recognizers[i],
          ),
        },
    ];
    final highlight = PostHighlight._of(context);
    final children = highlight == null
        ? parts
        : [
            for (final part in parts)
              ..._highlighted(
                part,
                highlight.pattern,
                highlight.fill,
                highlight.ink,
              ),
          ];

    final span = TextSpan(style: widget.style, children: children);
    final limit = _expanded ? null : widget.maxLines;
    if (limit == null) {
      if (!widget.homeReferenceStyle || !_expanded || widget.inlineShowMore) {
        return Text.rich(span);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text.rich(span), _homeMoreButton(true, tappableStyle)],
      );
    }

    // Measure first: the control exists only when the text really overflows.
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveStyle = DefaultTextStyle.of(context).style
            .merge(widget.style);
        final direction = Directionality.of(context);
        final scaler = MediaQuery.textScalerOf(context);
        final key = _RichTextLayoutKey(
          maxWidth: constraints.maxWidth,
          limit: limit,
          scaler: scaler,
          style: effectiveStyle,
          direction: direction,
          spans: _spans,
          inlineShowMore: widget.inlineShowMore,
          highlight: highlight,
          tappableStyle: tappableStyle,
        );
        if (_layoutKey != key) {
          final painter = TextPainter(
            text: TextSpan(style: effectiveStyle, children: children),
            textDirection: direction,
            textScaler: scaler,
            maxLines: limit,
          )..layout(maxWidth: constraints.maxWidth);
          final overflows = painter.didExceedMaxLines;
          if (overflows && widget.inlineShowMore) {
            final measured = _measureInline(
              painter,
              constraints.maxWidth,
              limit,
              children,
              effectiveStyle,
              tappableStyle,
              scaler,
              direction,
            );
            _cachedCutCount = measured.cutCount;
            _cachedInlineHeight = measured.totalHeight;
            _cachedTarget = measured.target;
          }
          painter.dispose();
          _cachedOverflows = overflows;
          _layoutKey = key;
        }
        if (!_cachedOverflows) return Text.rich(span);
        if (widget.inlineShowMore) {
          return _buildInline(
            children,
            effectiveStyle,
            tappableStyle,
            _cachedCutCount,
            _cachedInlineHeight,
            _cachedTarget,
          );
        }
        if (widget.homeReferenceStyle) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(span, maxLines: limit, overflow: TextOverflow.clip),
              _homeMoreButton(false, tappableStyle),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(span, maxLines: limit, overflow: TextOverflow.clip),
            Semantics(
              button: true,
              label: 'Show more',
              excludeSemantics: true,
              onTap: () => setState(() => _expanded = true),
              child: AppInkWell(
                focusOutset: AppFocusEdge.aroundText,
                onTap: () => setState(() => _expanded = true),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTapTarget,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: Text(
                      'Show more',
                      style: tappableStyle.merge(widget.style),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Iterable<InlineSpan> _highlighted(
    TextSpan part,
    Pattern pattern,
    Color fill,
    Color ink,
  ) sync* {
    final text = part.text!;
    final matches = pattern.allMatches(text).toList();
    if (matches.isEmpty) {
      yield part;
      return;
    }
    final marked = TextStyle(
      color: ink,
      backgroundColor: fill,
      fontWeight: FontWeight.w700,
    );
    TextSpan slice(int start, int end, {TextStyle? style}) => TextSpan(
      text: text.substring(start, end),
      style: part.style?.merge(style) ?? style,
      recognizer: part.recognizer,
      semanticsLabel: start == 0 && end == text.length
          ? part.semanticsLabel
          : null,
    );
    var start = 0;
    for (final hit in matches) {
      if (hit.start > start) yield slice(start, hit.start);
      yield slice(hit.start, hit.end, style: marked);
      start = hit.end;
    }
    if (start < text.length) yield slice(start, text.length);
  }

  Widget _homeMoreButton(bool expanded, TextStyle style) {
    final label = expanded ? 'Show less' : 'Show more';
    return AppTapArea(
      child: Semantics(
        button: true,
        child: AppInkWell(
          focusOutset: AppFocusEdge.aroundText,
          onTap: () => setState(() => _expanded = !expanded),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              child: Text(label, style: widget.style?.merge(style) ?? style),
            ),
          ),
        ),
      ),
    );
  }

  void _expand() => setState(() => _expanded = true);

  /// [children] cut to their first [count] characters (the last span may be
  /// partial; it loses its screen-reader label, which described all of it).
  List<InlineSpan> _take(List<InlineSpan> children, int count) {
    final out = <InlineSpan>[];
    var left = count;
    for (final child in children) {
      if (left <= 0) break;
      final span = child as TextSpan;
      final text = span.text ?? '';
      if (text.length <= left) {
        out.add(span);
        left -= text.length;
        continue;
      }
      var end = left;
      // Never split a surrogate pair.
      if (end > 0 && (text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
      out.add(
        TextSpan(
          text: text.substring(0, end),
          style: span.style,
          recognizer: span.recognizer,
        ),
      );
      break;
    }
    // Trailing blanks and newlines would push the ellipsis off the line.
    while (out.isNotEmpty) {
      final last = out.last as TextSpan;
      final trimmed = (last.text ?? '').trimRight();
      if (trimmed.isEmpty) {
        out.removeLast();
      } else {
        if (trimmed.length != last.text!.length) {
          out[out.length - 1] = TextSpan(
            text: trimmed,
            style: last.style,
            recognizer: last.recognizer,
            semanticsLabel: last.semanticsLabel,
          );
        }
        break;
      }
    }
    return out;
  }

  /// Measures the longest prefix of [children] that fits in [limit] lines with
  /// "... Show more" after it, using the already-laid-out [overflowPainter]'s
  /// line metrics and [TextPainter.getPositionForOffset] to narrow the search
  /// range to a handful of characters.
  ({int cutCount, double totalHeight, Rect target}) _measureInline(
    TextPainter overflowPainter,
    double maxWidth,
    int limit,
    List<InlineSpan> children,
    TextStyle base,
    TextStyle tappableStyle,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final more = TextSpan(
      text: 'Show more',
      style: tappableStyle,
      semanticsLabel: '',
    );
    TextSpan build(int count) => TextSpan(
      style: base,
      children: [
        ..._take(children, count),
        const TextSpan(text: '\u2026 '),
        more,
      ],
    );

    TextPainter paint(TextSpan s) =>
        TextPainter(text: s, textDirection: direction, textScaler: scaler)
          ..layout(maxWidth: maxWidth);

    var total = 0;
    for (final child in children) {
      total += ((child as TextSpan).text ?? '').length;
    }
    var lo = 0;
    var hi = total;
    final metrics = overflowPainter.computeLineMetrics();
    if (metrics.length >= limit) {
      final lastLine = metrics[limit - 1];
      final y = lastLine.baseline;
      final endX = direction == TextDirection.rtl ? 0.0 : maxWidth;
      final endOffset = overflowPainter
          .getPositionForOffset(Offset(endX, y))
          .offset
          .clamp(0, total);
      // The cutoff cannot exceed the end of the last allowed line (+1 for
      // trailing whitespace that `_take` trims).
      hi = math.min(total, endOffset + 1);
      final suffixPainter = paint(
        TextSpan(
          style: base,
          children: [
            const TextSpan(text: '\u2026 '),
            more,
          ],
        ),
      );
      final suffixWidth = suffixPainter.width;
      suffixPainter.dispose();
      final estX = direction == TextDirection.rtl
          ? math.min(maxWidth, suffixWidth)
          : math.max(0.0, maxWidth - suffixWidth);
      final est = overflowPainter
          .getPositionForOffset(Offset(estX, y))
          .offset
          .clamp(0, hi);
      final estPainter = paint(build(est));
      final estFits = estPainter.computeLineMetrics().length <= limit;
      estPainter.dispose();
      if (estFits) {
        lo = est;
      } else {
        hi = math.max(0, est - 1);
      }
    }
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      final p = paint(build(mid));
      final fits = p.computeLineMetrics().length <= limit;
      p.dispose();
      if (fits) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    final cut = build(lo);
    final painter = paint(cut);
    final cutLength = cut.toPlainText(includeSemanticsLabels: false).length;
    final boxes = painter.getBoxesForSelection(
      TextSelection(
        baseOffset: cutLength - 'Show more'.length,
        extentOffset: cutLength,
      ),
    );
    final size = painter.size;
    painter.dispose();
    var target = Rect.zero;
    var extra = 0.0;
    if (boxes.isNotEmpty) {
      final box = boxes
          .map((b) => b.toRect())
          .reduce((a, b) => a.expandToInclude(b));
      final width = math.max(box.width, AppSpacing.minTapTarget);
      final height = math.max(box.height, AppSpacing.minTapTarget);
      final left = (box.center.dx - width / 2)
          .clamp(0.0, math.max(0.0, maxWidth - width))
          .toDouble();
      // Ends at the bottom of the line, growing upwards over the line above;
      // only what still does not fit sticks out below.
      final top = math.max(0.0, box.bottom - height);
      target = Rect.fromLTWH(left, top, width, height);
      extra = math.max(0.0, target.bottom - size.height);
    }
    return (cutCount: lo, totalHeight: size.height + extra, target: target);
  }

  /// Renders the clamped inline "... Show more" text using the memoized cutoff
  /// and tap target rect.
  Widget _buildInline(
    List<InlineSpan> children,
    TextStyle base,
    TextStyle tappableStyle,
    int cutCount,
    double totalHeight,
    Rect target,
  ) {
    final cut = TextSpan(
      style: base,
      children: [
        ..._take(children, cutCount),
        const TextSpan(text: '\u2026 '),
        TextSpan(
          text: 'Show more',
          style: tappableStyle,
          // The 48 dp overlay below takes the tap and is the screen-reader
          // button; the span itself stays out of the semantics tree.
          semanticsLabel: '',
        ),
      ],
    );
    return SizedBox(
      height: totalHeight,
      child: Stack(
        children: [
          Positioned(top: 0, left: 0, right: 0, child: Text.rich(cut)),
          if (!target.isEmpty)
            Positioned.fromRect(
              rect: target,
              child: Semantics(
                key: const ValueKey('post-text-show-more'),
                button: true,
                label: 'Show more',
                excludeSemantics: true,
                onTap: _expand,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _expand,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RichTextLayoutKey {
  const _RichTextLayoutKey({
    required this.maxWidth,
    required this.limit,
    required this.scaler,
    required this.style,
    required this.direction,
    required this.spans,
    required this.inlineShowMore,
    required this.highlight,
    required this.tappableStyle,
  });

  final double maxWidth;
  final int limit;
  final TextScaler scaler;
  final TextStyle style;
  final TextDirection direction;
  final List<PostSpan> spans;
  final bool inlineShowMore;
  final ({Pattern pattern, Color fill, Color ink})? highlight;
  final TextStyle tappableStyle;

  @override
  bool operator ==(Object other) =>
      other is _RichTextLayoutKey &&
      maxWidth == other.maxWidth &&
      limit == other.limit &&
      scaler == other.scaler &&
      style == other.style &&
      direction == other.direction &&
      identical(spans, other.spans) &&
      inlineShowMore == other.inlineShowMore &&
      highlight == other.highlight &&
      tappableStyle == other.tappableStyle;

  @override
  int get hashCode => Object.hash(
    maxWidth,
    limit,
    scaler,
    style,
    direction,
    identityHashCode(spans),
    inlineShowMore,
    highlight,
    tappableStyle,
  );
}
