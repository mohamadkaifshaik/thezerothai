// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The reader view for [_ArticlesScreenState]: one layout at every width.
///
/// A phone has the article edge to edge under a full-bleed cover. From 600 dp
/// the article is a centred column of at most [AppSize.readableMax] with the
/// cover inside it, and its type steps up. The byline, the reading progress,
/// the floating action pill and the replies are the same everywhere.
extension _ArticlesReader on _ArticlesScreenState {
  Widget _reader() {
    final imagesOn = _imagesEnabled();
    final record = _record!;
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final words = record.draft.wordCount;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        wide ? AppSpacing.lg : AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!record.published)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.lg),
              child: Text('Only you can view this unpublished Article.'),
            ),
          if (record.topic.isNotEmpty || words > 0) ...[
            Text(
              [
                if (record.topic.isNotEmpty) record.topic.toUpperCase(),
                if (words > 0) '${articleReadMinutes(words)} MIN READ',
              ].join(' · '),
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppFontSize.small,
                height: 16 / 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: context.appColors.accentText,
              ),
            ),
            const SizedBox(height: 8),
          ],
          ArticleTextDirectionality(
            text: record.draft.title,
            child: Text(
              record.draft.title,
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: wide ? 40 : 28,
                height: wide ? 48 / 40 : 34 / 28,
                fontWeight: FontWeight.w800,
                letterSpacing: wide ? -1 : -.6,
                color: _readerInk(context),
              ),
            ),
          ),
          if (record.authorName.isNotEmpty ||
              record.authorHandle.isNotEmpty) ...[
            const SizedBox(height: 10),
            _byline(record),
          ],
          SizedBox(height: wide ? 24 : 14),
          // The prose: at most [kArticleProseMax] a line, from the start
          // edge under the title (the column may be wider).
          LayoutBuilder(
            builder: (context, constraints) => Padding(
              padding: EdgeInsetsDirectional.only(
                end: math.max(0, constraints.maxWidth - kArticleProseMax),
              ),
              child: SelectionArea(
                child: _readerBlocks(record, wide: wide, imagesOn: imagesOn),
              ),
            ),
          ),
        ],
      ),
    );
    // A published article has its post: the action pill floats over the
    // page and the replies follow the article's end.
    final conversation =
        record.published &&
        widget.reader &&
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
          if (!wide)
            _readerCover(record.coverUrl, wide: false)
          else if (record.coverUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                0,
              ),
              child: _readerCover(record.coverUrl, wide: true),
            ),
          content,
          if (conversation) const _ArticleEndMark(),
        ],
      );
      return _ArticleReadingProgress(
        key: ValueKey(record.draft.id),
        articleKey: _articleKey,
        pill: pill,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The column, centred: the space beside it is still the page,
            // so a wheel or a drag there scrolls it.
            final side = EdgeInsets.symmetric(
              horizontal: math.max(
                0,
                (constraints.maxWidth - AppSize.readableMax) / 2,
              ),
            );
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: side,
                  sliver: SliverToBoxAdapter(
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
                ),
                if (replies)
                  SliverPadding(
                    padding: side,
                    sliver: const PostRepliesSliver(),
                  ),
                // Room to scroll the last reply out from under the pill.
                if (pill != null)
                  const SliverToBoxAdapter(
                    child: SizedBox(height: AppArticleReader.pillReserve),
                  ),
                const ShellBottomInsetSliver(),
              ],
            );
          },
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

  /// The cover: on a phone full bleed and [AppArticleReader.coverHeight]
  /// tall (the rings when there is none); from 600 dp in the column at the
  /// editor's 5:2. A cover that fails to load shows the rings too.
  Widget _readerCover(String url, {required bool wide}) {
    const fallback = ColoredBox(
      color: AppArticleReader.ink,
      child: Center(
        child: CustomPaint(
          size: Size.square(160),
          painter: _ArticleCoverRings(),
        ),
      ),
    );
    final image = ExcludeSemantics(
      child: url.isEmpty
          ? fallback
          : LayoutBuilder(
              builder: (context, constraints) {
                final px = constraints.maxWidth.isFinite &&
                        constraints.maxWidth > 0
                    ? (constraints.maxWidth *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()
                    : null;
                return CachedNetworkImage(
                  key: const ValueKey('article-reader-cover'),
                  imageUrl: url,
                  cacheKey: stableMediaCacheKey(url),
                  imageRenderMethodForWeb: kMediaRenderMethodForWeb,
                  memCacheWidth: px != null && px > 0 ? px : null,
                  fit: BoxFit.cover,
                  placeholder: (_, _) =>
                      const ColoredBox(color: AppArticleReader.ink),
                  errorWidget: (_, _, _) => fallback,
                );
              },
            ),
    );
    if (!wide) {
      return SizedBox(height: AppArticleReader.coverHeight, child: image);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: AspectRatio(aspectRatio: 5 / 2, child: image),
    );
  }

  /// The author (avatar, name, date), which opens their profile, and Follow
  /// for a viewer who can follow them.
  Widget _byline(ArticleRecord record) {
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
    final handle = record.authorHandle;
    final canOpen =
        handle.isNotEmpty &&
        !isUnavailableUserId(authorId) &&
        GoRouter.maybeOf(context) != null;
    final who = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppAvatar(
          url: record.authorAvatar,
          name: name,
          radius: AppArticleReader.avatarSize / 2,
          fallbackTint: AppPalette.navyDeep,
        ),
        const SizedBox(width: 10),
        Flexible(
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
                    fontSize: AppFontSize.label,
                    height: 17 / 14,
                    fontWeight: FontWeight.w700,
                    color: _readerInk(context),
                  ),
                ),
              ),
              Text(
                [
                  DateFormat(
                    'd MMM y',
                  ).format((record.publishedAt ?? record.updatedAt).toLocal()),
                  if (record.editedAt case final edited?)
                    'Updated ${DateFormat('d MMM y').format(edited.toLocal())}',
                ].join(' · '),
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: AppFontSize.caption,
                  height: 15 / 12,
                  color: _lightReader(context)
                      ? AppPalette.mutedOnLight
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final padded = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: who,
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: canOpen
                ? MergeSemantics(
                    child: Semantics(
                      link: true,
                      hint: 'Opens their profile',
                      child: InkWell(
                        key: const ValueKey('article-byline'),
                        borderRadius: BorderRadius.circular(AppRadius.tile),
                        onTap: () => context.go(AppRouter.profilePath(handle)),
                        child: padded,
                      ),
                    ),
                  )
                : padded,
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
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: name),
        const SizedBox(width: AppSpacing.xs),
        VerifiedBadge(kind: tick, nameStyle: name.style),
      ],
    );
  }

  Widget _readerBlocks(
    ArticleRecord record, {
    required bool wide,
    required bool imagesOn,
  }) {
    final children = <Widget>[];
    ArticleBlockKind? previous;
    final numbers = articleListNumbers(record.draft.blocks.map((b) => b.kind));
    for (final (index, block) in record.draft.blocks.indexed) {
      final kind = block.kind;
      if (kind == ArticleBlockKind.unknown) continue;
      if (previous != null) {
        final gap = switch (kind) {
          ArticleBlockKind.heading1 || ArticleBlockKind.heading2 => 20.0,
          ArticleBlockKind.quote || ArticleBlockKind.code => 18.0,
          _
              when previous == ArticleBlockKind.heading1 ||
                  previous == ArticleBlockKind.heading2 =>
            8.0,
          _ when previous == ArticleBlockKind.code => 18.0,
          _ => AppSpacing.md,
        };
        children.add(SizedBox(height: wide ? gap * 1.25 : gap));
      }
      children.add(switch (kind) {
        ArticleBlockKind.divider => const Divider(),
        ArticleBlockKind.image => ArticleImageBlock(
          block: block,
          media: record.images[block.mediaId],
          enabled: imagesOn,
        ),
        _ => _readerText(block, wide: wide, number: numbers[index]),
      });
      previous = kind;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  /// [number]: the item's number in its numbered list (0 for other blocks).
  Widget _readerText(ArticleBlock block, {required bool wide, int number = 0}) {
    final code = block.kind == ArticleBlockKind.code;
    final text = _ReaderRichText(
      block: block,
      style: _readerBlockStyle(context, block.kind, wide: wide),
      prefix: switch (block.kind) {
        ArticleBlockKind.bulletedListItem => '• ',
        ArticleBlockKind.numberedListItem => '$number. ',
        _ => '',
      },
      linkColor: context.appColors.accentText,
      onLink: (link) => unawaited(_openArticleLink(link)),
      softWrap: !code,
    );
    if (code) {
      // Code keeps its lines: it scrolls sideways in its own surface, and
      // reads left to right whatever the page's direction.
      return DecoratedBox(
        key: const ValueKey('article-code-block'),
        decoration: BoxDecoration(
          color: _readerCodeSurface(context),
          borderRadius: BorderRadius.circular(AppRadius.tile),
          border: Border.all(color: _readerRule(context)),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: text,
          ),
        ),
      );
    }
    final plain = block.runs.map((run) => run.text).join();
    if (block.kind == ArticleBlockKind.heading1 ||
        block.kind == ArticleBlockKind.heading2) {
      return ArticleTextDirectionality(
        text: plain,
        child: Semantics(header: true, child: text),
      );
    }
    if (block.kind != ArticleBlockKind.quote) {
      return ArticleTextDirectionality(text: plain, child: text);
    }
    return ArticleTextDirectionality(
      text: plain,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(color: AppPalette.teal, width: 3),
          ),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(wide ? 23 : 19, 4, 0, 4),
          child: text,
        ),
      ),
    );
  }

  /// Opens [link] from the article after the reader agrees to leave the
  /// app for it (where it goes is shown in full first).
  Future<void> _openArticleLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null ||
        !const {'http', 'https', 'mailto'}.contains(uri.scheme)) {
      _snack('This link can’t be opened.');
      return;
    }
    // An article whose post our team marked as a scam warning gets the same
    // warning before any web link in it opens as a post's link does.
    final scam = _record?.scamStory;
    if (scam != null &&
        uri.scheme != 'mailto' &&
        featureEnabledSnapshot(context, kFeatureFullStory)) {
      final go = await confirmScamLink(
        context,
        repository: null,
        postId: _record?.postId ?? '',
        summary: scam,
        uri: uri,
      );
      if (!go || !mounted) return;
      await _launchArticleLink(uri);
      return;
    }
    final open = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open this link?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uri.scheme == 'mailto'
                  ? 'This opens your email app.'
                  : 'This leaves DZEROTH for ${uri.host}.',
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              link,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open link'),
          ),
        ],
      ),
    );
    if (open != true || !mounted) return;
    await _launchArticleLink(uri);
  }

  Future<void> _launchArticleLink(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && mounted) _snack('Couldn’t open this link.');
  }

  void _snack(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// One text block of the reader: its runs, after [prefix] (a list item's
/// bullet or number), with each linked run tappable ([onLink]). Selection
/// comes from the [SelectionArea] around the article.
class _ReaderRichText extends StatefulWidget {
  const _ReaderRichText({
    required this.block,
    required this.style,
    required this.prefix,
    required this.linkColor,
    required this.onLink,
    this.softWrap = true,
  });

  final ArticleBlock block;
  final TextStyle? style;
  final String prefix;
  final Color linkColor;
  final ValueChanged<String> onLink;
  final bool softWrap;

  @override
  State<_ReaderRichText> createState() => _ReaderRichTextState();
}

class _ReaderRichTextState extends State<_ReaderRichText> {
  /// One per run, null for a run without a link.
  var _taps = <TapGestureRecognizer?>[];

  @override
  void initState() {
    super.initState();
    _taps = _recognizers();
  }

  @override
  void didUpdateWidget(_ReaderRichText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.block, widget.block)) {
      _disposeTaps();
      _taps = _recognizers();
    }
  }

  @override
  void dispose() {
    _disposeTaps();
    super.dispose();
  }

  List<TapGestureRecognizer?> _recognizers() => [
    for (final run in widget.block.runs)
      if (run.link case final link?)
        (TapGestureRecognizer()..onTap = () => widget.onLink(link))
      else
        null,
  ];

  void _disposeTaps() {
    for (final tap in _taps) {
      tap?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final runs = widget.block.runs;
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          if (widget.prefix.isNotEmpty) TextSpan(text: widget.prefix),
          for (final (index, run) in runs.indexed)
            if (_taps[index] case final tap?)
              TextSpan(
                text: run.text,
                style: articleRunStyle(run).copyWith(
                  color: widget.linkColor,
                  decorationColor: widget.linkColor,
                ),
                recognizer: tap,
                mouseCursor: SystemMouseCursors.click,
              )
            else
              TextSpan(text: run.text, style: articleRunStyle(run)),
        ],
      ),
      softWrap: widget.softWrap,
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

Color _readerCodeSurface(BuildContext context) => _lightReader(context)
    ? AppArticleReader.codeSurface
    : Theme.of(context).colorScheme.surfaceContainerHighest;

/// The reader's type for a block of [kind]; one step larger from 600 dp
/// ([wide]).
TextStyle _readerBlockStyle(
  BuildContext context,
  ArticleBlockKind kind, {
  required bool wide,
}) {
  final ink = _readerInk(context);
  return switch (kind) {
    ArticleBlockKind.heading1 => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: wide ? 26 : 20,
      height: wide ? 32 / 26 : 24 / 20,
      fontWeight: FontWeight.w800,
      color: ink,
    ),
    ArticleBlockKind.heading2 => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: wide ? 22 : 20,
      height: wide ? 28 / 22 : 24 / 20,
      fontWeight: FontWeight.w800,
      color: ink,
    ),
    ArticleBlockKind.quote => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: wide ? 20 : 18,
      height: wide ? 30 / 20 : 27 / 18,
      fontWeight: FontWeight.w600,
      color: ink,
    ),
    ArticleBlockKind.code => TextStyle(
      fontFamily: 'monospace',
      fontSize: wide ? 15 : 14,
      height: 22 / 14,
      color: ink,
    ),
    _ => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: wide ? 19 : 17,
      height: wide ? 31 / 19 : 27 / 17,
      fontWeight: FontWeight.w400,
      fontVariations: const [
        FontVariation('opsz', 32),
        FontVariation('wght', 400),
      ],
      letterSpacing: -.1,
      color: _lightReader(context) ? AppArticleReader.prose : ink,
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

/// The reader's frame: the reading progress over the page and, when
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

/// The reader's top bar, which scrolls away as the article scrolls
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
