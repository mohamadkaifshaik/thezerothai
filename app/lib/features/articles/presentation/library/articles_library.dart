// ignore_for_file: invalid_use_of_protected_member

part of '../articles_screen.dart';

/// The article library (drafts and published lists) for [_ArticlesScreenState].
extension _ArticlesLibrary on _ArticlesScreenState {
  Widget _failure() => _unavailable
      ? AppEmptyView(
          key: const ValueKey('article-unavailable'),
          icon: DzIcons.document,
          title: 'Article unavailable',
          subtitle: 'This article was deleted or isn\u2019t available.',
          action: AppPillButton(
            label: 'Go back',
            onPressed: () => unawaited(_back()),
          ),
        )
      : AppEmptyView(
          icon: DzIcons.document,
          title: 'Article unavailable',
          subtitle: 'We couldn\u2019t load this article right now.',
          action: AppPillButton(label: 'Retry', onPressed: _load),
        );

  /// The library beside the page: its own title, New article and the lists.
  Widget _libraryPane() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          _framed(context) ? 20 : AppSpacing.sm,
          AppSpacing.smd,
          AppSpacing.smd,
          10,
        ),
        child: Row(
          children: [
            if (widget.articleId == null && !_framed(context))
              AppIconButton(
                icon: DzIcons.left,
                tooltip: 'Back',
                onPressed: () => unawaited(_back()),
              ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Articles',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            IconButton.filled(
              tooltip: 'New article',
              style: IconButton.styleFrom(
                backgroundColor: context.appColors.primaryFill,
                foregroundColor: context.appColors.primaryFillLabel,
                fixedSize: const Size.square(40),
                minimumSize: Size.zero,
              ),
              onPressed: _creating ? null : _create,
              icon: const DzIcon(DzIcons.plus),
            ),
          ],
        ),
      ),
      Expanded(
        child: _sideLoading && _page == null
            ? const PostListSkeleton(
                mediaEvery: 0,
                semanticsLabel: 'Loading articles',
              )
            : _library(beside: true),
      ),
    ],
  );

  /// The author's drafts or published articles. On a page of its own the
  /// drafts are followed by what is published, so one scroll shows all.
  /// [beside]: next to an open article.
  Widget _library({bool beside = false}) {
    String tab(String name, int? count) =>
        count == null ? name : '$name, $count';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            beside ? 2 : AppSpacing.smd,
            AppSpacing.md,
            beside ? 10 : AppSpacing.smd,
          ),
          child: AppSegmentedChoice(
            label: 'Articles library',
            choices: [
              (false, tab('Drafts', _draftCount)),
              (true, tab('Published', _publishedCount)),
            ],
            selected: _publishedTab,
            onChanged: _showTab,
          ),
        ),
        Expanded(child: _libraryList(beside: beside)),
      ],
    );
  }

  Widget _libraryList({required bool beside}) {
    final both = !beside && !_publishedTab;
    final shown = _page;
    if (shown == null) {
      return _listFailed.contains(_publishedTab)
          ? AppEmptyView(
              key: Key('articles-library-error-$_publishedTab'),
              icon: DzIcons.warning,
              title: 'Couldn’t load your Articles',
              subtitle: 'Check your connection and try again.',
              action: AppPillButton(
                label: 'Retry',
                onPressed: () => unawaited(_refreshTab(_publishedTab)),
              ),
            )
          : const PostListSkeleton(rows: 4, mediaEvery: 0);
    }
    final published = both ? _pages[true] : null;
    final more = published != null && published.articles.isNotEmpty;
    if (shown.articles.isEmpty && beside) {
      // The page beside it invites to write.
      return AppEmptyView(
        icon: DzIcons.document,
        title: _publishedTab ? 'Nothing published yet' : 'No drafts yet',
      );
    }
    if (shown.articles.isEmpty && !more) {
      return AppEmptyView(
        icon: DzIcons.document,
        title: _publishedTab
            ? 'Your published Articles live here'
            : 'This is where you write',
        subtitle: _publishedTab
            ? null
            : 'Continue a draft or create a new Article',
        action: _publishedTab
            ? null
            : AppPillButton(
                label: 'New article',
                onPressed: _creating ? null : _create,
              ),
      );
    }
    final items = <Widget>[
      for (final record in shown.articles) _libraryRow(record),
      if (shown.nextPageToken.isNotEmpty) _loadMore(_publishedTab),
      if (more) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            18,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Semantics(
            header: true,
            child: Text(
              'Published',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        for (final record in published.articles) _libraryRow(record),
        if (published.nextPageToken.isNotEmpty) _loadMore(true),
      ],
    ];
    return RefreshIndicator(
      onRefresh: () async {
        await _refreshTab(_publishedTab);
        if (both) await _refreshTab(true);
      },
      child: ListView.builder(
        key: PageStorageKey('articles-library-$_publishedTab'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl,
        ),
        itemCount: items.length,
        itemBuilder: (_, index) => items[index],
      ),
    );
  }

  Widget _loadMore(bool published) => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Center(
      child: AppPillButton(
        label: 'Load more',
        variant: AppButtonVariant.outline,
        compact: true,
        busy: _loadingMore,
        busySemanticsLabel: 'Loading more Articles',
        onPressed: _loadingMore ? null : () => _more(published),
      ),
    ),
  );

  /// "Draft, edited 5 minutes ago"; "Dec 14, 1.2K views, 21 replies".
  String _aboutOf(ArticleRecord record) {
    final now = DateTime.now();
    if (!record.published) {
      return 'Draft, edited ${formatRelativeTimeSpoken(record.updatedAt, now)}';
    }
    final open = _updating && record.draft.id == widget.articleId;
    return [
      formatDayNear(record.publishedAt ?? record.updatedAt, now),
      if (record.viewCount case final views?)
        '${formatCompactCount(views)} ${views == 1 ? 'view' : 'views'}',
      if (record.replyCount case final n when n > 0)
        '${formatCompactCount(n)} ${n == 1 ? 'reply' : 'replies'}',
      if (open && _changes.value > 0) _changesText(_changes.value),
    ].join(', ');
  }

  String _changesText(int count) =>
      '$count ${count == 1 ? 'change' : 'changes'}';

  Widget _libraryRow(ArticleRecord record) {
    final theme = Theme.of(context);
    final id = record.draft.id;
    final deleting = _deleting.contains(id);
    final open = widget.articleId == id;
    final location = record.published
        ? AppRouter.articlePath(id)
        : AppRouter.articleEditPath(id);
    final shareUrl = record.published
        ? ShareLinksScope.maybeOf(context)?.articleUrl(id)
        : null;
    final title = record.draft.title.trim();
    return Material(
      color: open ? context.appColors.tealTint : Colors.transparent,
      child: AppInkWell(
        key: ValueKey('article-row-$id'),
        onTap: deleting ? null : () => _navigate(location),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.xs,
            AppSpacing.smd,
          ),
          child: Row(
            children: [
              _RowCover(record.coverUrl),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Semantics(
                  selected: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        title.isEmpty ? 'Untitled' : title,
                        style: theme.textTheme.titleSmall,
                        // At large text it takes the lines it needs.
                        maxLines:
                            MediaQuery.textScalerOf(context).scale(1) < 1.5
                            ? 2
                            : null,
                        overflow: TextOverflow.fade,
                      ),
                      ValueListenableBuilder(
                        valueListenable: _changes,
                        builder: (_, _, _) => Text(
                          _aboutOf(record),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (deleting)
                const SizedBox.square(
                  dimension: AppSpacing.minTapTarget,
                  child: Center(child: AppSpinner(semanticsLabel: 'Deleting')),
                )
              else
                PopupMenuButton<_LibraryAction>(
                  tooltip: 'More options',
                  icon: DzIcon(
                    DzIcons.more,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onSelected: (action) => switch (action) {
                    _LibraryAction.edit => unawaited(
                      _navigate(AppRouter.articleUpdatePath(id)),
                    ),
                    _LibraryAction.copyLink => unawaited(
                      _copyArticleLink(shareUrl!),
                    ),
                    _LibraryAction.delete => unawaited(_delete(record)),
                  },
                  itemBuilder: (_) => [
                    if (record.published)
                      const PopupMenuItem(
                        value: _LibraryAction.edit,
                        child: AppMenuItemRow(
                          icon: DzIcons.compose,
                          label: 'Edit article',
                        ),
                      ),
                    if (shareUrl != null)
                      const PopupMenuItem(
                        value: _LibraryAction.copyLink,
                        child: AppMenuItemRow(
                          icon: DzIcons.link,
                          label: 'Copy link',
                        ),
                      ),
                    const PopupMenuItem(
                      value: _LibraryAction.delete,
                      child: AppMenuItemRow(
                        icon: DzIcons.trash,
                        label: 'Delete',
                        destructive: true,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyArticleLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    showAppSnack(context, 'Link copied');
  }

  Future<void> _more(bool published) async {
    final previousPage = _pages[published];
    if (_loadingMore || previousPage == null) return;
    final loadGeneration = _loadGeneration;
    setState(() => _loadingMore = true);
    try {
      final page = await _repository.list(
        published: published,
        pageToken: previousPage.nextPageToken,
      );
      if (mounted &&
          loadGeneration == _loadGeneration &&
          _pages[published] == previousPage) {
        setState(
          () => _pages[published] = ArticlePage([
            ...previousPage.articles,
            ...page.articles,
          ], nextPageToken: page.nextPageToken),
        );
      }
    } catch (error) {
      if (mounted && loadGeneration == _loadGeneration) {
        setState(() => _error = _message(error));
      }
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
      } else {
        _loadingMore = false;
      }
    }
  }
}

enum _LibraryAction { edit, copyLink, delete }

/// An article's cover in its library row, or a sheet of paper.
class _RowCover extends StatelessWidget {
  const _RowCover(this.url);

  final String url;

  static const _size = Size(72, 54);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final paper = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: DzIcon(
          DzIcons.document,
          size: 22,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.field),
      child: SizedBox.fromSize(
        size: _size,
        child: url.isEmpty
            ? paper
            : AppNetworkImage(
                url,
                expand: true,
                decodeWidth:
                    (_size.width * MediaQuery.devicePixelRatioOf(context))
                        .round(),
                errorBuilder: (_) => paper,
              ),
      ),
    );
  }
}

/// Beside the library with no article open: the draft edited last, to go on
/// with, or an invitation to write the first one.
class _ArticlesStart extends StatelessWidget {
  const _ArticlesStart({
    required this.draft,
    required this.words,
    required this.onContinue,
    required this.onNew,
  });

  /// The draft edited last; null without one.
  final ArticleRecord? draft;

  /// Its words; null until it is read.
  final int? words;
  final VoidCallback? onContinue;
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = this.draft;
    final String text;
    if (draft == null) {
      text =
          'Write something longer than a post. It stays a draft until you '
          'publish it.';
    } else {
      final title = draft.draft.title.trim();
      final has = [
        if (words case final words?) '$words ${words == 1 ? 'word' : 'words'}',
        if (draft.coverUrl.isNotEmpty) 'a cover',
      ].join(' and ');
      text = [
        if (has.isNotEmpty) '“${title.isEmpty ? 'Untitled' : title}” has $has.',
        'You edited ${has.isEmpty ? '“${title.isEmpty ? 'Untitled' : title}”' : 'it'} '
            '${formatRelativeTimeSpoken(draft.updatedAt, DateTime.now())}.',
      ].join(' ');
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: const SizedBox(
                  height: 180,
                  child: AppScene(AppSceneKind.books),
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  draft == null
                      ? 'This is where you write'
                      : 'Pick up where you left off',
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              Text(
                text,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 10,
                runSpacing: AppSpacing.sm,
                children: [
                  if (draft != null)
                    AppPillButton(
                      label: 'Continue writing',
                      onPressed: onContinue,
                    ),
                  AppPillButton(
                    label: 'New article',
                    variant: draft == null
                        ? AppButtonVariant.primary
                        : AppButtonVariant.outline,
                    onPressed: onNew,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
