// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The article library (drafts and published lists) for [_ArticlesScreenState].
extension _ArticlesLibrary on _ArticlesScreenState {
  Widget _failure() => _unavailable
      ? AppEmptyView(
          key: const ValueKey('article-unavailable'),
          icon: Icons.article_outlined,
          title: 'Article unavailable',
          subtitle: 'This article was deleted or isn\u2019t available.',
          action: AppPillButton(
            label: 'Go back',
            onPressed: () => unawaited(_back()),
          ),
        )
      : AppEmptyView(
          icon: Icons.article_outlined,
          title: 'Article unavailable',
          subtitle: 'We couldn\u2019t load this article right now.',
          action: AppPillButton(label: 'Retry', onPressed: _load),
        );
  Widget _writingWelcome() => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This is where you write',
              style: Theme.of(context).textTheme.headlineLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Continue a draft or create a new Article',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppPillButton(label: 'Write', onPressed: _creating ? null : _create),
          ],
        ),
      ),
    ),
  );
  Widget _library() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Column(
      children: [
        if (widget.articleId != null)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text('Articles', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Create article',
                  onPressed: _creating ? null : _create,
                  icon: const Icon(Icons.edit_note),
                ),
              ],
            ),
          ),
        AppTabBar(
          style: AppTabBarStyle.zNotifications,
          controller: _libraryTabs,
          semanticLabel: 'Articles library',
          selectedIndex: _publishedTab ? 1 : 0,
          onChanged: (index) {
            _libraryTabs.animateTo(
              index,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : null,
            );
            _showTab(index == 1);
          },
          tabs: const [
            AppTab(label: 'Drafts'),
            AppTab(label: 'Published'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _libraryTabs,
            children: [
              _libraryTabPage(published: false, theme: theme, colors: colors),
              _libraryTabPage(published: true, theme: theme, colors: colors),
            ],
          ),
        ),
      ],
    );
    return widget.articleId == null ? AppMainColumn(child: content) : content;
  }

  Widget _libraryTabPage({
    required bool published,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    final shown = _pages[published];
    if (shown == null && (_publishedTab != published || _tabLoading)) {
      return const PostListSkeleton(rows: 4);
    }
    if (shown == null && _listFailed.contains(published)) {
      return AppEmptyView(
        key: Key('articles-library-error-$published'),
        icon: Icons.cloud_off_outlined,
        title: 'Couldn\u2019t load your Articles',
        subtitle: 'Check your connection and try again.',
        action: AppPillButton(
          label: 'Retry',
          onPressed: () => unawaited(_refreshTab(published)),
        ),
      );
    }
    if (shown == null || shown.articles.isEmpty) {
      return AppEmptyView(
        icon: Icons.article_outlined,
        title: published
            ? 'Your published Articles live here'
            : 'This is where you write',
        subtitle: published ? null : 'Continue a draft or create a new Article',
        action: published
            ? null
            : AppPillButton(label: 'Write', onPressed: _creating ? null : _create),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _refreshTab(published),
      child: ListView.separated(
        key: PageStorageKey('articles-library-$published'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl,
        ),
        itemCount:
            shown.articles.length + (shown.nextPageToken.isEmpty ? 0 : 1),
        separatorBuilder: (_, _) =>
            Divider(height: 1, color: colors.outlineVariant),
        itemBuilder: (context, index) {
          if (index == shown.articles.length) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: AppPillButton(
                  label: 'Load more',
                  variant: AppButtonVariant.outline,
                  compact: true,
                  busy: _loadingMore,
                  busySemanticsLabel: 'Loading more Articles',
                  onPressed: _loadingMore ? null : _more,
                ),
              ),
            );
          }
          return _libraryRow(shown.articles[index], theme, colors);
        },
      ),
    );
  }

  Widget _libraryRow(
    ArticleRecord record,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final id = record.draft.id;
    final deleting = _deleting.contains(id);
    final location = record.published
        ? AppRouter.articlePath(id)
        : AppRouter.articleEditPath(id);
    final formattedDate = DateFormat.yMMMd().format(record.updatedAt.toLocal());
    final shareUrl = record.published
        ? ShareLinksScope.maybeOf(context)?.articleUrl(id)
        : null;
    return InkWell(
      onTap: deleting ? null : () => _navigate(location),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppSpacing.md,
          top: AppSpacing.md,
          bottom: AppSpacing.md,
          end: AppSpacing.xs,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.draft.title.isEmpty
                        ? '(Needs title)'
                        : record.draft.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    // A published article is never edited again, so its last
                    // change is when it was published.
                    '${record.published ? 'Published' : 'Draft'} · '
                    '$formattedDate',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (record.summary.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      record.summary,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (deleting)
              const SizedBox.square(
                dimension: 48,
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Deleting',
                    ),
                  ),
                ),
              )
            else
              PopupMenuButton<_LibraryAction>(
                tooltip: 'More options',
                onSelected: (action) => switch (action) {
                  _LibraryAction.open => unawaited(_navigate(location)),
                  _LibraryAction.copyLink => unawaited(
                    _copyArticleLink(shareUrl!),
                  ),
                  _LibraryAction.delete => unawaited(_delete(record)),
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _LibraryAction.open,
                    child: Text(record.published ? 'Read' : 'Edit'),
                  ),
                  if (shareUrl != null)
                    const PopupMenuItem(
                      value: _LibraryAction.copyLink,
                      child: Text('Copy link'),
                    ),
                  PopupMenuItem(
                    value: _LibraryAction.delete,
                    child: Text(
                      'Delete',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _copyArticleLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('Link copied')));
  }

  Future<void> _more() async {
    if (_loadingMore || _page == null) return;
    final loadGeneration = _loadGeneration;
    final published = _publishedTab;
    final previousPage = _page!;
    setState(() => _loadingMore = true);
    try {
      final page = await _repository.list(
        published: published,
        pageToken: previousPage.nextPageToken,
      );
      if (mounted &&
          loadGeneration == _loadGeneration &&
          published == _publishedTab &&
          _page == previousPage) {
        setState(
          () => _page = ArticlePage([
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

enum _LibraryAction { open, copyLink, delete }
