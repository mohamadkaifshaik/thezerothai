// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The article library (drafts and published lists) for [_ArticlesScreenState].
extension _ArticlesLibrary on _ArticlesScreenState {
  Widget _failure() => AppEmptyView(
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
            AppPillButton(
              label: 'Write',
              onPressed: _busy ? null : _create,
            ),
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
                  child: Text(
                    'Articles',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Create article',
                  onPressed: _busy ? null : _create,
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
            final published = index == 1;
            if (_publishedTab == published) return;
            setState(() => _publishedTab = published);
            unawaited(widget.articleId == null ? _load() : _loadSide());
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
    return widget.articleId == null
        ? AppMainColumn(child: content)
        : content;
  }

  Widget _libraryTabPage({
    required bool published,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    if (_publishedTab != published) {
      return const PostListSkeleton(rows: 4);
    }
    if (_page == null || _page!.articles.isEmpty) {
      return AppEmptyView(
        icon: Icons.article_outlined,
        title: published
            ? 'Your published Articles live here'
            : 'This is where you write',
        subtitle: published
            ? null
            : 'Continue a draft or create a new Article',
        action: published
            ? null
            : AppPillButton(
                label: 'Write',
                onPressed: _busy ? null : _create,
              ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl,
      ),
      itemCount:
          _page!.articles.length + (_page!.nextPageToken.isEmpty ? 0 : 1),
      separatorBuilder: (_, _) =>
          Divider(height: 1, color: colors.outlineVariant),
      itemBuilder: (context, index) {
        if (index == _page!.articles.length) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: AppPillButton(
                label: 'Load more',
                variant: AppButtonVariant.outline,
                compact: true,
                onPressed: _more,
              ),
            ),
          );
        }
        final record = _page!.articles[index];
        final formattedDate = DateFormat.yMMMd().format(
          record.updatedAt.toLocal(),
        );
        return InkWell(
          onTap: () => _navigate(
            record.published
                ? '/articles/${record.draft.id}'
                : '/compose/articles/edit/${record.draft.id}',
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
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
                        '${record.published ? 'Published' : 'Draft'} · $formattedDate',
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
                PopupMenuButton<String>(
                  onSelected: (_) => _delete(record),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  Future<void> _more() async {
    if (_loadingMore || _page == null) return;
    final loadGeneration = _loadGeneration;
    final published = _publishedTab;
    final previousPage = _page!;
    _loadingMore = true;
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
      _loadingMore = false;
    }
  }
}
