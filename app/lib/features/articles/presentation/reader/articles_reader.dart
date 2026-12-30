// ignore_for_file: invalid_use_of_protected_member

part of '../articles_screen.dart';

/// The article as its readers get it, for [_ArticlesScreenState]: the page
/// under `/articles/:id`, the author's preview, and both without the frame
/// (focus mode).
///
/// One column at every width: the title, the words it was shared with, who
/// wrote it and when, the cover, the text. The type steps up from 600 dp and
/// once more in focus mode.
extension _ArticlesReader on _ArticlesScreenState {
  /// Focus mode over a published article: text only.
  bool get _readingFocus => widget.focus && widget.reader;

  Widget _reader() {
    final record = _record!;
    if (_previewCard && !widget.reader) return _feedCardPreview(record);
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    // A published article has its post: what to do with it stays in a bar
    // under the page, and the replies follow the article.
    final conversation =
        record.published &&
        widget.reader &&
        !widget.focus &&
        context.read<PostsRepository?>() != null &&
        GoRouter.maybeOf(context) != null;
    // Read here, in this screen's build: [page] runs in the conversation's.
    final actionsOn =
        context.read<EngagementCubit?>() != null &&
        _readerFeature(context, kFeatureEngagement);
    final shareUrl = ShareLinksScope.maybeOf(context)
        ?.articleUrl(record.draft.id);
    final article = _article(record, wide: wide);
    final plansOn = conversation && _readerFeature(context, kFeatureBeacons);
    final authorId = record.draft.authorId;
    final next =
        plansOn && authorId != context.read<OnboardingBloc?>()?.state.myUserId
        ? context.read<BeaconsRepository?>()
        : null;
    Widget page(PostView? view, {required bool replies, ThreadCubit? thread}) {
      final bar = view != null && actionsOn
          ? _ArticleActionBar(
              view: view,
              shareUrl: shareUrl,
              onReply: () => unawaited(_replyToArticle(view, thread)),
            )
          : null;
      return Column(
        children: [
          if (widget.reader) _ReadingProgressLine(_progress),
          if (_readingFocus) _focusBar(record),
          Expanded(
            child: _ReadingScroll(
              key: ValueKey(record.draft.id),
              articleKey: _articleKey,
              progress: _progress,
              onDirection: _readingFocus
                  ? (on) => _showFocusControls(!on)
                  : null,
              onTap: _readingFocus ? () => _showFocusControls(true) : null,
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: bar != null || widget.preview,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // The column, centred: the space beside it is still the
                    // page, so a wheel or a drag there scrolls it.
                    final column = widget.focus && widget.reader
                        ? AppArticleReader.focusColumn
                        : AppArticleReader.column;
                    final side = EdgeInsets.symmetric(
                      horizontal: math.max(
                        wide ? AppSpacing.lg : AppArticleReader.phoneGutter,
                        (constraints.maxWidth - column) / 2,
                      ),
                    );
                    return CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: side,
                          sliver: SliverToBoxAdapter(
                            child: KeyedSubtree(
                              key: _articleKey,
                              child: article,
                            ),
                          ),
                        ),
                        if (next != null)
                          SliverPadding(
                            padding: _bodySide(side),
                            sliver: SliverToBoxAdapter(
                              child: _AuthorNextPlan(
                                key: ValueKey('next-plan-$authorId'),
                                authorId: authorId,
                                repository: next,
                                progress: _progress,
                              ),
                            ),
                          ),
                        if (replies) ...[
                          if (next == null)
                            SliverPadding(
                              padding: _bodySide(side),
                              sliver: const SliverToBoxAdapter(
                                child: Divider(height: 1),
                              ),
                            ),
                          SliverPadding(
                            padding: _bodySide(side),
                            sliver: const PostRepliesSliver(),
                          ),
                        ],
                        const ShellBottomInsetSliver(),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          ?bar,
          if (widget.preview && widget.focus) _previewPill(record),
        ],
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

  /// The column's sides for rows that bring their own 16 dp (a reply, a
  /// plan): their words line up with the article's.
  EdgeInsets _bodySide(EdgeInsets side) =>
      EdgeInsets.symmetric(horizontal: math.max(0, side.left - AppSpacing.md));

  Widget _article(ArticleRecord record, {required bool wide}) {
    final theme = Theme.of(context);
    final gap = wide ? AppArticleReader.gapWide : AppArticleReader.gapPhone;
    final caption = record.publicationCaption.trim();
    final title = record.draft.title;
    return Padding(
      padding: EdgeInsets.only(
        top: wide ? AppSpacing.xl : AppArticleReader.gapPhone,
        bottom: AppSpacing.xl,
      ),
      child: SelectionArea(
        focusNode: _selection,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            ArticleTextDirectionality(
              text: title,
              child: Semantics(
                header: true,
                child: Text(title, style: _titleStyle(context, wide: wide)),
              ),
            ),
            // Said again by the title when it was shared without words.
            if (caption.isNotEmpty && caption != title.trim())
              ArticleTextDirectionality(
                text: caption,
                child: Text(
                  caption,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: wide ? 20 : 18,
                    height: wide ? 29 / 20 : 26 / 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            _byline(record),
            if (record.coverUrl.isNotEmpty) _readerCover(record.coverUrl),
            _readerBlocks(record, wide: wide, imagesOn: _imagesEnabled()),
          ],
        ),
      ),
    );
  }

  /// Reply from the bar: the reply page, then the reply in [thread]'s list.
  Future<void> _replyToArticle(PostView view, ThreadCubit? thread) async {
    final created = await context.push<PostView>(
      AppRouter.composeReplyPath(view.post.postId),
    );
    if (created != null && thread != null && !thread.isClosed) {
      thread.replyPosted(created);
    }
  }

  Widget _readerCover(String url) {
    final fallback = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: SizedBox(
          height: AppArticleReader.coverHeight(MediaQuery.sizeOf(context)),
          child: LayoutBuilder(
            builder: (context, constraints) => AppNetworkImage(
              url,
              key: const ValueKey('article-reader-cover'),
              expand: true,
              decodeWidth:
                  (constraints.maxWidth *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
              placeholder: fallback,
              errorBuilder: (_) => fallback,
            ),
          ),
        ),
      ),
    );
  }

  /// Who wrote it (which opens their profile), the day and the reading time,
  /// and Follow for a viewer who can follow them.
  Widget _byline(ArticleRecord record) {
    final theme = Theme.of(context);
    // A draft has no post to name its author: it is the viewer.
    final me = context.select(
      (OnboardingBloc? bloc) => record.published ? null : bloc?.state.profile,
    );
    final handle = record.authorHandle.isEmpty
        ? me?.handle ?? ''
        : record.authorHandle;
    final shown = record.authorName.isEmpty
        ? me?.displayName ?? ''
        : record.authorName;
    final name = shown.isEmpty ? (handle.isEmpty ? '' : '@$handle') : shown;
    final authorId = record.draft.authorId;
    final viewerId = context.select((OnboardingBloc? bloc) {
      final state = bloc?.state;
      return state != null && state.enabledFeatures.contains(kFeatureGraph)
          ? state.myUserId
          : null;
    });
    final graphRepository = context.read<GraphRepository?>();
    final canOpen =
        record.published &&
        handle.isNotEmpty &&
        !isUnavailableUserId(authorId) &&
        GoRouter.maybeOf(context) != null;
    final minutes = articleReadMinutes(record.draft.wordCount);
    final now = DateTime.now();
    final who = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        AppAvatar(
          url: record.authorAvatar.isEmpty
              ? me?.avatarThumbUrl ?? ''
              : record.authorAvatar,
          name: name,
          radius: AppArticleReader.avatarSize / 2,
        ),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (name.isNotEmpty)
                _authorName(
                  record,
                  Text(
                    name,
                    // At large text it wraps before it loses its end.
                    maxLines: MediaQuery.textScalerOf(context).scale(1) < 1.5
                        ? 1
                        : 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              Text(
                [
                  formatPastDay(record.publishedAt ?? record.updatedAt, now),
                  if (record.editedAt case final edited?)
                    'updated ${formatPastDay(edited, now)}',
                  '$minutes min read',
                ].join(', '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final padded = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: who,
      ),
    );
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: canOpen
                ? MergeSemantics(
                    child: Semantics(
                      link: true,
                      hint: 'Opens their profile',
                      child: AppInkWell(
                        key: const ValueKey('article-byline'),
                        link: true,
                        borderRadius: BorderRadius.circular(AppRadius.field),
                        onTap: () => context.go(AppRouter.profilePath(handle)),
                        child: padded,
                      ),
                    ),
                  )
                : padded,
          ),
        ),
        if (record.published &&
            !widget.focus &&
            viewerId != null &&
            authorId.isNotEmpty &&
            !isUnavailableUserId(authorId) &&
            authorId != viewerId &&
            graphRepository != null)
          _ArticleFollow(
            key: ValueKey((viewerId, authorId, graphRepository)),
            authorId: authorId,
            repository: graphRepository,
          ),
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
    final gap = wide ? AppArticleReader.gapWide : AppArticleReader.gapPhone;
    bool listed(ArticleBlockKind? kind) =>
        kind == ArticleBlockKind.bulletedListItem ||
        kind == ArticleBlockKind.numberedListItem;
    final children = <Widget>[];
    ArticleBlockKind? previous;
    final numbers = articleListNumbers(record.draft.blocks.map((b) => b.kind));
    for (final (index, block) in record.draft.blocks.indexed) {
      final kind = block.kind;
      if (kind == ArticleBlockKind.unknown) continue;
      if (previous != null) {
        children.add(
          SizedBox(
            // The items of one list stay together.
            height: listed(kind) && kind == previous ? AppSpacing.sm : gap,
          ),
        );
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
      style: _textStyle(context, block.kind, wide: wide, focus: _readingFocus),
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
        decoration: _codeSurface(context),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(AppSpacing.md),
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
    return ArticleTextDirectionality(text: plain, child: _quoted(text));
  }

  /// A quote's line at the start of [text].
  Widget _quoted(Widget text) => DecoratedBox(
    decoration: BoxDecoration(
      border: BorderDirectional(
        start: BorderSide(color: context.appColors.accentText, width: 3),
      ),
    ),
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        18,
        AppSpacing.xs,
        0,
        AppSpacing.xs,
      ),
      child: text,
    ),
  );

  /// Opens [link] from the article after the reader agrees to leave the
  /// app for it (where it goes is shown in full first).
  Future<void> _openArticleLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null ||
        !const {'http', 'https', 'mailto'}.contains(uri.scheme)) {
      showAppSnack(context, 'This link can’t be opened.');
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
    final open = await showAppDialog<bool>(
      context: context,
      maxWidth: AppSize.alertDialogMax,
      builder: (context) => AppDialog(
        title: 'Open this link?',
        body: Column(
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
          AppPillButton(
            label: 'Cancel',
            variant: AppButtonVariant.outline,
            onPressed: () => Navigator.pop(context, false),
          ),
          AppPillButton(
            label: 'Open link',
            onPressed: () => Navigator.pop(context, true),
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
    if (!opened && mounted) showAppSnack(context, 'Couldn’t open this link.');
  }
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

/// The title of an article, read or written.
TextStyle _titleStyle(BuildContext context, {required bool wide}) {
  final size = wide ? 44.0 : 32.0;
  return Theme.of(context).textTheme.displaySmall!.copyWith(
    fontSize: size,
    height: (wide ? 48 : 37) / size,
    fontWeight: AppTypeTokens.weightDisplay,
    letterSpacing: -0.03 * size,
  );
}

/// The type of a block of [kind], read or written; a step larger from 600 dp
/// ([wide]) and one more there in [focus] mode.
TextStyle _textStyle(
  BuildContext context,
  ArticleBlockKind kind, {
  required bool wide,
  bool focus = false,
}) {
  final theme = Theme.of(context);
  final ink = theme.colorScheme.onSurface;
  TextStyle type(
    double size,
    double line, {
    FontWeight? weight,
    Color? color,
  }) => theme.textTheme.bodyLarge!.copyWith(
    fontSize: size,
    height: line / size,
    fontWeight: weight,
    letterSpacing: weight == AppTypeTokens.weightDisplay ? -0.015 * size : null,
    color: color ?? ink,
  );
  final (size, line) = !wide
      ? (18.0, 29.0)
      : focus
      ? (20.0, 33.0)
      : (19.0, 31.0);
  return switch (kind) {
    ArticleBlockKind.heading1 =>
      wide
          ? type(26, 32, weight: AppTypeTokens.weightDisplay)
          : type(23, 29, weight: AppTypeTokens.weightDisplay),
    ArticleBlockKind.heading2 =>
      wide
          ? type(22, 28, weight: AppTypeTokens.weightDisplay)
          : type(20, 26, weight: AppTypeTokens.weightDisplay),
    ArticleBlockKind.quote => type(
      size,
      line,
      weight: AppTypeTokens.weightLabel,
    ),
    ArticleBlockKind.code => type(
      wide ? 15 : 14,
      wide ? 23 : 22,
    ).copyWith(fontFamily: 'monospace'),
    _ => type(size, line, color: context.appColors.text2),
  };
}

BoxDecoration _codeSurface(BuildContext context) => BoxDecoration(
  color: Theme.of(context).colorScheme.surfaceContainerHigh,
  borderRadius: BorderRadius.circular(AppRadius.field),
);

/// How far the article is read, over the page.
class _ReadingProgressLine extends StatelessWidget {
  const _ReadingProgressLine(this.progress);

  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: progress,
    builder: (context, value, _) => LinearProgressIndicator(
      value: value,
      minHeight: AppArticleReader.progressHeight,
      color: context.appColors.accentText,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.zero,
      trackGap: 0,
      stopIndicatorRadius: 0,
      semanticsLabel: 'Reading progress',
    ),
  );
}

/// Keeps [progress] over the page's scroll: how much of the article
/// ([articleKey], not the replies below it) is read, full once its end is in
/// view, at once for one that fits the window.
class _ReadingScroll extends StatefulWidget {
  const _ReadingScroll({
    super.key,
    required this.articleKey,
    required this.progress,
    required this.child,
    this.onDirection,
    this.onTap,
  });

  final GlobalKey articleKey;
  final ValueNotifier<double> progress;

  /// Told of each scroll: true reading on (down), false going back up.
  final ValueChanged<bool>? onDirection;

  /// A tap anywhere on the page, a word or the space around it.
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_ReadingScroll> createState() => _ReadingScrollState();
}

class _ReadingScrollState extends State<_ReadingScroll> {
  Offset? _pressed;

  void _measure(ScrollMetrics metrics) {
    final box = widget.articleKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    // The scroll offset at which the article's end reaches the bottom.
    final end = box.size.height - metrics.viewportDimension;
    widget.progress.value = end <= 0
        ? 1.0
        : (metrics.pixels / end).clamp(0.0, 1.0);
  }

  bool _own(ScrollMetrics metrics, int depth) =>
      depth == 0 && metrics.axis == Axis.vertical;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (event) {
          if (_own(event.metrics, event.depth)) _measure(event.metrics);
          return false;
        },
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (event) {
            if (!_own(event.metrics, event.depth)) return false;
            _measure(event.metrics);
            final delta = event.scrollDelta ?? 0;
            final metrics = event.metrics;
            // Past an end (an iOS bounce) nobody is reading either way.
            if (delta != 0 && !metrics.outOfRange) {
              widget.onDirection?.call(
                delta > 0 && metrics.pixels > metrics.minScrollExtent,
              );
            }
            return false;
          },
          // Not a tap recognizer: the text's own (selection, links) would
          // win over it.
          child: Listener(
            onPointerDown: (event) => _pressed = event.position,
            onPointerUp: (event) {
              final from = _pressed;
              if (from == null) return;
              if ((event.position - from).distance < kTouchSlop) {
                widget.onTap?.call();
              }
            },
            child: widget.child,
          ),
        ),
      );
}
