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
                    imageRenderMethodForWeb: kMediaRenderMethodForWeb,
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
    // A published article has its post: the action pill floats over the
    // page and the replies follow the article's end.
    final conversation =
        record.published &&
        context.read<PostsRepository?>() != null &&
        GoRouter.maybeOf(context) != null;
    // Read here, in this screen's build: [page] runs in the conversation's.
    final actionsOn =
        context.read<EngagementCubit?>() != null &&
        _readerFeature(context, kFeatureEngagement);
    final shareUrl = ShareLinksScope.maybeOf(context)
        ?.articleUrl(record.draft.id);
    Widget page(PostView? view, {required bool replies, ThreadCubit? thread}) {
      final pill = view != null && actionsOn
          ? _ArticleActionPill(
              view: view,
              shareUrl: shareUrl,
              onReply: () => unawaited(_replyToArticle(view, thread)),
            )
          : null;
      final article = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _phoneCover(record.coverUrl),
          content,
          if (conversation) const _ArticleEndMark(),
        ],
      );
      return _ArticleReadingProgress(
        key: ValueKey(record.draft.id),
        articleKey: _articleKey,
        pill: pill,
        child: LayoutBuilder(
          builder: (context, constraints) => CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: _articleKey,
                  // Alone, the article fills the page; with replies they
                  // follow it at once.
                  child: conversation
                      ? article
                      : ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: article,
                        ),
                ),
              ),
              if (replies) const PostRepliesSliver(),
              // Room to scroll the last reply out from under the pill.
              if (pill != null)
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppArticleReader.pillReserve),
                ),
              const ShellBottomInsetSliver(),
            ],
          ),
        ),
      );
    }

    if (!conversation) return page(null, replies: false);
    return _ArticleConversation(
      key: ValueKey(record.postId),
      postId: record.postId,
      builder: (context, view, replies) =>
          page(view, replies: replies, thread: context.read<ThreadCubit?>()),
    );
  }

  /// Reply from the pill: the reply page, then the reply in [thread]'s list.
  Future<void> _replyToArticle(PostView view, ThreadCubit? thread) async {
    final created = await context.push<PostView>(
      AppRouter.composeReplyPath(view.post.postId),
    );
    if (created != null && thread != null && !thread.isClosed) {
      thread.replyPosted(created);
    }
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
    final numbers = articleListNumbers(record.draft.blocks.map((b) => b.kind));
    for (final (index, block) in record.draft.blocks.indexed) {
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
        _ => _readerText(block, phone: phone, number: numbers[index]),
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

  /// [number]: the item's number in its numbered list (0 for other blocks).
  Widget _readerText(
    ArticleBlock block, {
    required bool phone,
    int number = 0,
  }) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText.rich(
          TextSpan(
            style: _readerBlockStyle(context, block.kind, phone: phone),
            children: [
              if (block.kind == ArticleBlockKind.bulletedListItem)
                const TextSpan(text: '• '),
              if (block.kind == ArticleBlockKind.numberedListItem)
                TextSpan(text: '$number. '),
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

/// The phone reader's frame: the reading progress over the page and, when
/// given, the floating [pill] over its bottom.
///
/// Both measure the article ([articleKey], cover to end mark), not the
/// replies below it: the progress is full once the article's end is in view.
/// The pill slides away while reading down the article and comes back
/// scrolling up, at the top, and from the article's end on (as the top bar
/// does, an iOS bounce past the end is not a scroll up).
class _ArticleReadingProgress extends StatefulWidget {
  const _ArticleReadingProgress({
    super.key,
    required this.articleKey,
    this.pill,
    required this.child,
  });

  final GlobalKey articleKey;
  final Widget? pill;
  final Widget child;

  @override
  State<_ArticleReadingProgress> createState() =>
      _ArticleReadingProgressState();
}

class _ArticleReadingProgressState extends State<_ArticleReadingProgress> {
  double _progress = 0;
  bool _pillShown = true;

  bool _onScroll(ScrollUpdateNotification event) {
    final metrics = event.metrics;
    if (event.depth != 0 ||
        metrics.axis != Axis.vertical ||
        metrics.maxScrollExtent <= 0) {
      return false;
    }
    final box = widget.articleKey.currentContext?.findRenderObject();
    final articleHeight = box is RenderBox && box.hasSize
        ? box.size.height
        : metrics.maxScrollExtent + metrics.viewportDimension;
    // The scroll offset at which the article's end reaches the bottom.
    final end = articleHeight - metrics.viewportDimension;
    final progress = end <= 0 ? 1.0 : (metrics.pixels / end).clamp(0.0, 1.0);
    final delta = event.scrollDelta ?? 0;
    var shown = _pillShown;
    if (metrics.pixels <= metrics.minScrollExtent || metrics.pixels >= end) {
      shown = true;
    } else if (metrics.pixels <= metrics.maxScrollExtent) {
      if (delta > 0) shown = false;
      if (delta < 0) shown = true;
    }
    if (progress != _progress || shown != _pillShown) {
      setState(() {
        _progress = progress;
        _pillShown = shown;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final pill = widget.pill;
    final page = NotificationListener<ScrollUpdateNotification>(
      onNotification: _onScroll,
      child: widget.child,
    );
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
        // Always a Stack, so the page keeps its scroll position when the
        // pill arrives (the post loads after the article).
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: page),
              if (pill != null)
                PositionedDirectional(
                  start: AppArticleReader.pillMargin,
                  end: AppArticleReader.pillMargin,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.only(
                      bottom: AppArticleReader.pillMargin,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppArticleReader.pillMaxWidth,
                        ),
                        child: _SlidingPill(shown: _pillShown, child: pill),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// [child] in place while [shown], else slid down off the screen (instantly
/// under the platform's reduce-motion setting), out of touch and of the
/// accessibility tree.
class _SlidingPill extends StatelessWidget {
  const _SlidingPill({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(
        excluding: !shown,
        child: AnimatedSlide(
          offset: shown ? Offset.zero : const Offset(0, 2),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: duration,
            child: child,
          ),
        ),
      ),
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
