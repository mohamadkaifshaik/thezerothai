// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The reader view for [_ArticlesScreenState].
extension _ArticlesReader on _ArticlesScreenState {
  Widget _reader({required bool phone}) {
    final imagesOn = _imagesEnabled();
    final record = _record!;
    final theme = Theme.of(context);
    final content = AppMainColumn(
      showVerticalBorders: !phone,
      child: Padding(
        padding: phone
            ? const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              )
            : const EdgeInsets.all(AppSpacing.lg),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_record!.published)
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Text('Only you can view this unpublished Article.'),
                ),
              if (!phone && record.coverUrl.isNotEmpty)
                AspectRatio(
                  aspectRatio: 5 / 2,
                  child: CachedNetworkImage(
                    imageUrl: record.coverUrl,
                    cacheKey: stableMediaCacheKey(record.coverUrl),
                    fit: BoxFit.cover,
                  ),
                ),
              if (phone &&
                  (record.topic.isNotEmpty || record.draft.wordCount > 0)) ...[
                Text(
                  [
                    if (record.topic.isNotEmpty) record.topic.toUpperCase(),
                    if (record.draft.wordCount > 0)
                      '${(record.draft.wordCount / 200).ceil()} MIN READ',
                  ].join(' · '),
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 13,
                    height: 16 / 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: context.appColors.accentText,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                record.draft.title,
                style: phone
                    ? TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 28,
                        height: 34 / 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.6,
                        color: _readerInk(context),
                      )
                    : theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
              ),
              if (phone &&
                  (record.authorName.isNotEmpty ||
                      record.authorHandle.isNotEmpty)) ...[
                const SizedBox(height: 14),
                _phoneByline(record),
              ] else if (record.authorName.isNotEmpty ||
                  record.authorHandle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    children: [
                      AppAvatar(
                        url: _record!.authorAvatar,
                        name: _record!.authorName.isEmpty
                            ? _record!.authorHandle
                            : _record!.authorName,
                        radius: 20,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // No display name: @handle is the name (as on
                            // phones), with the tick after it, and not twice.
                            _authorName(
                              record,
                              Text(
                                _record!.authorName.isEmpty
                                    ? '@${_record!.authorHandle}'
                                    : _record!.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_record!.authorName.isNotEmpty)
                              Text(
                                '@${_record!.authorHandle}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(height: phone ? 18 : AppSpacing.lg),
              // The prose: at most [kArticleProseMax] a line, from the
              // start edge under the title (the column may be wider).
              LayoutBuilder(
                builder: (context, constraints) => Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: math.max(0, constraints.maxWidth - kArticleProseMax),
                  ),
                  child: _readerBlocks(
                    record,
                    phone: phone,
                    imagesOn: imagesOn,
                  ),
                ),
              ),
              if (!phone && record.published)
                TextButton(
                  onPressed: () => context.push('/post/${_record!.postId}'),
                  child: const Text('View conversation'),
                ),
            ],
          ),
        ),
      );
    if (!phone) return SingleChildScrollView(child: content);
    return _ArticleReadingProgress(
      key: ValueKey(record.draft.id),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_phoneCover(record.coverUrl), content],
                ),
              ),
              if (record.published && GoRouter.maybeOf(context) != null)
                SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      TextButton(
                        onPressed: () => context.push('/post/${record.postId}'),
                        child: const Text('View conversation'),
                      ),
                      TextButton(
                        onPressed: () => context.go(
                          '${AppRouter.articlePath(record.draft.id)}${widget.focus ? '' : '/focus'}',
                        ),
                        child: Text(
                          widget.focus ? 'Exit focus mode' : 'Focus mode',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneCover(String url) {
    const fallback = ColoredBox(
      color: AppArticleReader.ink,
      child: Center(
        child: CustomPaint(
          size: Size.square(160),
          painter: _ArticleCoverRings(),
        ),
      ),
    );
    return SizedBox(
      height: AppArticleReader.coverHeight,
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }

  Widget _phoneByline(ArticleRecord record) {
    final name = record.authorName.isEmpty
        ? '@${record.authorHandle}'
        : record.authorName;
    final authorId = record.draft.authorId;
    final viewerId = context.select((OnboardingBloc? bloc) {
      final state = bloc?.state;
      return state != null && state.enabledFeatures.contains(kFeatureGraph)
          ? state.myUserId
          : null;
    });
    final graphRepository = context.read<GraphRepository?>();
    return Row(
      children: [
        AppAvatar(
          url: record.authorAvatar,
          name: name,
          radius: AppArticleReader.avatarSize / 2,
          fallbackTint: AppPalette.navyDeep,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _authorName(
                record,
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 14,
                    height: 17 / 14,
                    fontWeight: FontWeight.w700,
                    color: _readerInk(context),
                  ),
                ),
              ),
              Text(
                DateFormat('d MMM y')
                    .format((record.publishedAt ?? record.updatedAt).toLocal()),
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12,
                  height: 15 / 12,
                  color: _lightReader(context)
                      ? AppPalette.mutedOnLight
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (record.published &&
            viewerId != null &&
            authorId.isNotEmpty &&
            !isUnavailableUserId(authorId) &&
            authorId != viewerId &&
            graphRepository != null) ...[
          const SizedBox(width: 10),
          _ArticleFollow(
            key: ValueKey((viewerId, authorId, graphRepository)),
            authorId: authorId,
            repository: graphRepository,
          ),
        ],
      ],
    );
  }

  /// The byline's [name] and, for a verified author, the tick after it
  /// (brand wins); a long name ellipsizes and the tick stays.
  Widget _authorName(ArticleRecord record, Text name) {
    final tick = verifiedKindOf(
      brand: record.authorVerified,
      subscriber: record.authorSubscriptionVerified,
    );
    if (tick == null) return name;
    return Row(
      children: [
        Flexible(child: name),
        const SizedBox(width: AppSpacing.xs),
        VerifiedBadge(kind: tick),
      ],
    );
  }

  Widget _readerBlocks(
    ArticleRecord record, {
    required bool phone,
    required bool imagesOn,
  }) {
    final children = <Widget>[];
    ArticleBlockKind? previous;
    for (final block in record.draft.blocks) {
      final kind = block.kind;
      if (kind == ArticleBlockKind.unknown) continue;
      if (phone && previous != null) {
        final gap = switch (kind) {
          ArticleBlockKind.heading1 || ArticleBlockKind.heading2 => 20.0,
          ArticleBlockKind.quote => 18.0,
          _
              when previous == ArticleBlockKind.heading1 ||
                  previous == ArticleBlockKind.heading2 =>
            8.0,
          _ => AppSpacing.md,
        };
        children.add(SizedBox(height: gap));
      }
      final child = switch (kind) {
        ArticleBlockKind.divider => const Divider(),
        ArticleBlockKind.image => ArticleImageBlock(
          block: block,
          media: record.images[block.mediaId],
          enabled: imagesOn,
        ),
        _ => _readerText(block, phone: phone),
      };
      children.add(
        phone
            ? child
            : Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: child,
              ),
      );
      previous = kind;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _readerText(ArticleBlock block, {required bool phone}) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText.rich(
          TextSpan(
            style: _readerBlockStyle(context, block.kind, phone: phone),
            children: [
              if (block.kind == ArticleBlockKind.bulletedListItem)
                const TextSpan(text: '• '),
              ...block.runs.map(
                (run) => TextSpan(text: run.text, style: articleRunStyle(run)),
              ),
            ],
          ),
        ),
        for (final link
            in block.runs.map((run) => run.link).whereType<String>().toSet())
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(link),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(link),
          ),
      ],
    );
    if (!phone || block.kind != ArticleBlockKind.quote) return text;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: AppPalette.teal, width: 3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(19, 4, 0, 4),
        child: text,
      ),
    );
  }
}

bool _lightReader(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light;

Color _readerInk(BuildContext context) => _lightReader(context)
    ? AppArticleReader.ink
    : Theme.of(context).colorScheme.onSurface;

Color _readerRule(BuildContext context) => _lightReader(context)
    ? AppArticleReader.rule
    : Theme.of(context).colorScheme.outlineVariant;

TextStyle? _readerBlockStyle(
  BuildContext context,
  ArticleBlockKind kind, {
  required bool phone,
}) {
  final style = _blockStyle(context, kind);
  if (!phone) return style;
  return switch (kind) {
    ArticleBlockKind.heading1 || ArticleBlockKind.heading2 => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 20,
      height: 24 / 20,
      fontWeight: FontWeight.w800,
      color: _readerInk(context),
    ),
    ArticleBlockKind.quote => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 18,
      height: 27 / 18,
      fontWeight: FontWeight.w600,
      color: _readerInk(context),
    ),
    ArticleBlockKind.code => style,
    _ => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 17,
      height: 27 / 17,
      letterSpacing: -.1,
      color: _lightReader(context)
          ? AppArticleReader.prose
          : _readerInk(context),
    ),
  };
}

class _ArticleCoverRings extends CustomPainter {
  const _ArticleCoverRings();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawCircle(
      center,
      70,
      paint..color = AppPalette.tealElectric.withValues(alpha: .3),
    );
    canvas.drawCircle(
      center,
      46,
      paint..color = AppPalette.tealElectric.withValues(alpha: .5),
    );
    canvas.drawCircle(
      center,
      10,
      paint
        ..color = AppPalette.tealElectric
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_ArticleCoverRings oldDelegate) => false;
}

class _ArticleReadingProgress extends StatefulWidget {
  const _ArticleReadingProgress({super.key, required this.child});

  final Widget child;

  @override
  State<_ArticleReadingProgress> createState() =>
      _ArticleReadingProgressState();
}

class _ArticleReadingProgressState extends State<_ArticleReadingProgress> {
  double _progress = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: _progress,
          minHeight: AppArticleReader.progressHeight,
          color: AppPalette.teal,
          backgroundColor: _readerRule(context),
          borderRadius: BorderRadius.zero,
          trackGap: 0,
          stopIndicatorRadius: 0,
          semanticsLabel: 'Reading progress',
        ),
        Expanded(
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (event) {
              if (event.depth != 0 || event.metrics.maxScrollExtent <= 0) {
                return false;
              }
              final progress =
                  (event.metrics.pixels / event.metrics.maxScrollExtent).clamp(
                    0.0,
                    1.0,
                  );
              if (progress != _progress) setState(() => _progress = progress);
              return false;
            },
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

/// The phone reader's top bar, which scrolls away as the article scrolls
/// down and comes back as it scrolls up (the [band] behind the status bar
/// stays). With no [bar], just [child].
class _ScrollAwayBar extends StatefulWidget {
  const _ScrollAwayBar({this.band, this.bar, required this.child});

  final PreferredSizeWidget? band;
  final PreferredSizeWidget? bar;
  final Widget child;

  @override
  State<_ScrollAwayBar> createState() => _ScrollAwayBarState();
}

class _ScrollAwayBarState extends State<_ScrollAwayBar> {
  /// How much of the bar is scrolled away, 0 to its height.
  double _hidden = 0;

  bool _onScroll(ScrollUpdateNotification notification) {
    final bar = widget.bar;
    final delta = notification.scrollDelta;
    // The article's own scroll only: not a sideways one or one inside it.
    if (bar == null ||
        delta == null ||
        notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final metrics = notification.metrics;
    // Past the end (an iOS bounce): the page springing back is not the
    // reader scrolling up.
    if (metrics.pixels > metrics.maxScrollExtent) return false;
    final height = bar.preferredSize.height;
    final hidden = metrics.pixels <= metrics.minScrollExtent
        ? 0.0
        : (_hidden + delta).clamp(0.0, height);
    if (hidden != _hidden) setState(() => _hidden = hidden);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bar = widget.bar;
    if (bar == null) return widget.child;
    final height = bar.preferredSize.height;
    return Column(
      children: [
        if (widget.band != null) widget.band!,
        MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: ClipRect(
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1 - _hidden / height,
              child: SizedBox(height: height, child: bar),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: _onScroll,
              child: widget.child,
            ),
          ),
        ),
      ],
    );
  }
}
