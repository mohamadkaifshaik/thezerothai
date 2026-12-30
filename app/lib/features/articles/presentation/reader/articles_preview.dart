// ignore_for_file: invalid_use_of_protected_member

part of '../articles_screen.dart';

/// The author's preview of a draft for [_ArticlesScreenState]: the reader's
/// own page, or the card people will see in the feed.
extension _ArticlesPreview on _ArticlesScreenState {
  /// Which of the two shows. [cardLabel] names the card in the room there is.
  Widget _previewChoice({required String cardLabel}) => AppSegmentedChoice(
    key: const ValueKey('article-preview-choice'),
    label: 'Preview as',
    choices: [(false, 'Article page'), (true, cardLabel)],
    selected: _previewCard,
    onChanged: (card) => setState(() => _previewCard = card),
  );

  /// The header has room for more than Publish: not on a phone, nor with large
  /// text.
  bool _previewHeaderWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile &&
      MediaQuery.textScalerOf(context).scale(1) < 1.3;

  /// The least header with the choice, the title and the buttons in it.
  static const double _choiceHeaderMin = 520;

  /// The choice beside the title where the page has room for it, else under
  /// the header (also on a tablet whose page shares the window with the
  /// library).
  bool _previewChoiceInHeader(BuildContext context) {
    if (!_previewHeaderWide(context)) return false;
    final window = MediaQuery.sizeOf(context).width;
    if (window >= AppBreakpoints.desktop) return true;
    final pane = ShellGeometry.maybeOf(context)?.content.width ?? window;
    final library = _libraryShown(context)
        ? AppArticlesLayout.libraryTablet
        : 0;
    return pane - library >= _choiceHeaderMin;
  }

  Widget _previewChoiceBar() => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.appColors.hairline)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 10,
      ),
      child: _previewChoice(cardLabel: 'Card in the feed'),
    ),
  );

  /// The post of [record] as the feed draws it, to look at only.
  Widget _feedCardPreview(ArticleRecord record) {
    final me = context.select((OnboardingBloc bloc) => bloc.state.profile);
    final now = Timestamp.fromDateTime(record.updatedAt.toUtc());
    final view = PostView(
      post: Post(
        postId: record.draft.id,
        text: _retryOptions?.caption ?? record.publicationCaption,
        createdAt: now,
        author: AuthorSnapshot(
          userId: me?.userId,
          handle: me?.handle,
          displayName: me?.displayName,
          avatarUrl: me?.avatarThumbUrl,
          verified: me?.verified,
        ),
        article: ArticlePreview(
          articleId: record.draft.id,
          title: record.draft.title,
          excerpt: record.summary,
          coverUrl: record.coverUrl,
          readMinutes: articleReadMinutes(record.draft.wordCount),
        ),
      ),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: AppSpacing.sm,
        bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSize.contentMax),
          child: ExcludeFocus(
            child: IgnorePointer(child: PostCard(view: view)),
          ),
        ),
      ),
    );
  }

  /// Under the preview without the frame: who sees it, back to writing, and
  /// Publish.
  Widget _previewPill(ArticleRecord record) {
    final colors = context.appColors;
    final light = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            10,
            AppSpacing.md,
            14,
          ),
          child: Center(
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: light
                    ? AppPalette.navy
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppSpacing.xl),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 6, 6),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Preview, only you',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: AppTypeTokens.weightLabel,
                        color: AppPalette.pearl,
                      ),
                    ),
                    if (!record.publicationPending)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppPalette.tealElectric,
                        ),
                        onPressed: () => unawaited(
                          _navigate(
                            '${AppRouter.articleEditPath(record.draft.id)}'
                            '/focus',
                          ),
                        ),
                        child: const Text('Edit'),
                      ),
                    _publishButton(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
