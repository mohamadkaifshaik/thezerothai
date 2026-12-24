// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

extension _ArticleReaderActions on _ArticlesScreenState {
  /// Of the page under `/articles/:id`: Focus mode and "More options".
  List<Widget> _readerActions() {
    final record = _loading ? null : _record;
    if (record == null || !record.published) return const [];
    return [
      if (GoRouter.maybeOf(context) != null)
        AppIconButton(
          icon: Icons.open_in_full,
          tooltip: 'Focus mode',
          onPressed: () => context.replace(
            '${AppRouter.articlePath(record.draft.id)}/focus',
          ),
        ),
      ?_readerMenu(record),
    ];
  }

  /// Focus mode's controls: leave, the time left, the text size and the
  /// theme. On a phone they go away reading on and come back scrolling up or
  /// at a tap.
  Widget _focusBar(ArticleRecord record) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final minutes = articleReadMinutes(record.draft.wordCount);
    final dark = theme.brightness == Brightness.dark;
    final sizes = context.read<TextSizeCubit?>();
    final modes = context.read<ThemeModeCubit?>();
    final bar = Padding(
      padding: phone
          ? const EdgeInsets.all(AppSpacing.sm)
          : const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        spacing: 4,
        children: [
          AppIconButton(
            icon: Icons.close,
            tooltip: 'Leave focus mode',
            onPressed: () => unawaited(_back()),
          ),
          Expanded(
            child: ValueListenableBuilder<double>(
              valueListenable: _progress,
              builder: (context, read, _) {
                final left = (minutes * (1 - read)).ceil();
                return Text(
                  left == 0 ? 'The end' : '$left min left',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
              },
            ),
          ),
          if (sizes != null)
            PopupMenuButton<AppTextSize>(
              tooltip: 'Text size',
              icon: const Icon(Icons.format_size),
              onSelected: (size) => unawaited(sizes.select(size)),
              itemBuilder: (_) => [
                for (final size in AppTextSize.values)
                  PopupMenuItem(
                    value: size,
                    child: AppMenuItemRow(
                      icon: Icons.format_size,
                      label: size.label,
                      selected: size == sizes.state,
                    ),
                  ),
              ],
            ),
          if (modes != null)
            AppIconButton(
              icon: dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              tooltip: dark ? 'Light theme' : 'Dark theme',
              onPressed: () => unawaited(
                modes.select(dark ? ThemeMode.light : ThemeMode.dark),
              ),
            ),
        ],
      ),
    );
    if (!phone) return bar;
    final shown = _focusControls;
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      alignment: Alignment.bottomCenter,
      child: shown ? bar : const SizedBox(width: double.infinity),
    );
  }

  void _showFocusControls(bool shown) {
    if (_focusControls != shown) setState(() => _focusControls = shown);
  }

  /// The reader's "More options": Copy link for everyone; Delete for the
  /// author; Report for anyone else (where reports are on). Null with no
  /// item to offer. While the article is being deleted, its progress.
  Widget? _readerMenu(ArticleRecord record) {
    final id = record.draft.id;
    if (_deleting.contains(id)) {
      return const SizedBox.square(
        dimension: AppSpacing.minTapTarget,
        child: Center(child: AppSpinner(semanticsLabel: 'Deleting')),
      );
    }
    final shareUrl = ShareLinksScope.maybeOf(context)?.articleUrl(id);
    final me = context.select((OnboardingBloc? bloc) => bloc?.state.myUserId);
    final mine = me != null && me.isNotEmpty && me == record.draft.authorId;
    final canReport =
        !mine &&
        record.postId.isNotEmpty &&
        _readerFeature(context, kFeatureReports) &&
        context.read<ModerationRepository?>() != null;
    if (shareUrl == null && !mine && !canReport) return null;
    return PopupMenuButton<_ReaderAction>(
      key: const ValueKey('article-reader-menu'),
      tooltip: 'More options',
      onSelected: (action) => switch (action) {
        _ReaderAction.copyLink => unawaited(_copyArticleLink(shareUrl!)),
        _ReaderAction.edit => unawaited(_editPublished(record)),
        _ReaderAction.delete => unawaited(_delete(record)),
        _ReaderAction.report => unawaited(_reportArticle(record)),
      },
      itemBuilder: (_) => [
        if (shareUrl != null)
          PopupMenuItem(
            value: _ReaderAction.copyLink,
            child: AppMenuItemRow(icon: Icons.link, label: 'Copy link'),
          ),
        if (canReport)
          PopupMenuItem(
            value: _ReaderAction.report,
            child: AppMenuItemRow(
              icon: Icons.flag_outlined,
              label: 'Report article',
            ),
          ),
        if (mine)
          PopupMenuItem(
            value: _ReaderAction.edit,
            child: AppMenuItemRow(
              icon: Icons.edit_outlined,
              label: 'Edit article',
            ),
          ),
        if (mine)
          PopupMenuItem(
            value: _ReaderAction.delete,
            child: AppMenuItemRow(
              icon: Icons.delete_outline,
              label: 'Delete',
              destructive: true,
            ),
          ),
      ],
    );
  }

  /// Opens the editor over the reader; an Update brings the reader back
  /// with the new version.
  Future<void> _editPublished(ArticleRecord record) async {
    final updated = await context.push<bool>(
      AppRouter.articleUpdatePath(record.draft.id),
    );
    if (updated == true && mounted) await _load(restoreLocal: false);
  }

  Future<void> _reportArticle(ArticleRecord record) async {
    final handle = record.authorHandle;
    await showReportSheet(
      context,
      targetType: ReportTargetType.REPORT_TARGET_TYPE_POST,
      targetId: record.postId,
      subject: handle.isEmpty ? 'this article' : '@$handle\u2019s article',
    );
  }
}

enum _ReaderAction { copyLink, edit, report, delete }

class _ArticleFollow extends StatefulWidget {
  const _ArticleFollow({
    super.key,
    required this.authorId,
    required this.repository,
  });

  final String authorId;
  final GraphRepository repository;

  @override
  State<_ArticleFollow> createState() => _ArticleFollowState();
}

class _ArticleFollowState extends State<_ArticleFollow> {
  late final _relationships = widget.repository.relationshipsFor([
    widget.authorId,
  ]);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, graph.Relationship>>(
      future: _relationships,
      initialData: {
        widget.authorId: ?widget.repository.cached(widget.authorId),
      },
      builder: (context, snapshot) {
        final relationship = snapshot.data?[widget.authorId];
        if (relationship == null) return const SizedBox.shrink();
        return BlocProvider(
          create: (context) => RelationshipCubit(
            graphRepository: widget.repository,
            userId: widget.authorId,
            initial: relationship,
          ),
          child: const FollowButton(large: true),
        );
      },
    );
  }
}

/// What the reader can do with the article's post: Reply, Repost, Like (with
/// their counts), Save and Share, the same [PostEngagementBar] as every post,
/// in a bar under the page. Share offers the article's link.
class _ArticleActionBar extends StatelessWidget {
  const _ArticleActionBar({
    required this.view,
    required this.onReply,
    this.shareUrl,
  });

  final PostView view;
  final VoidCallback onReply;
  final String? shareUrl;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('article-action-bar'),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.appColors.hairline)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppArticleReader.column,
            ),
            child: PostEngagementBar(
              view: view,
              onReply: onReply,
              shareUrl: shareUrl,
              // The views stat stays on the post page: five actions fit.
              focal: true,
              layout: PostActionBarLayout.spread,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The next plan of the article's author, after its end. Read once, when the
/// reader is past the middle; only the line where they host none.
class _AuthorNextPlan extends StatefulWidget {
  const _AuthorNextPlan({
    super.key,
    required this.authorId,
    required this.repository,
    required this.progress,
  });

  final String authorId;
  final BeaconsRepository repository;
  final ValueListenable<double> progress;

  @override
  State<_AuthorNextPlan> createState() => _AuthorNextPlanState();
}

class _AuthorNextPlanState extends State<_AuthorNextPlan> {
  static const _readFrom = 0.5;

  BeaconView? _plan;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_onProgress);
    _onProgress();
  }

  @override
  void dispose() {
    widget.progress.removeListener(_onProgress);
    super.dispose();
  }

  void _onProgress() {
    if (_asked || widget.progress.value < _readFrom) return;
    _asked = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final hosted = await widget.repository.listHosted(widget.authorId);
      if (mounted) setState(() => _plan = hosted.views.firstOrNull);
    } on AppException {
      // The article is whole without it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    // The line under the article, with the plan over it.
    if (plan == null) return const Divider(height: 1);
    return HostingNext(
      view: plan,
      onOpen: () => context.push(AppRouter.planPath(plan.beacon.beaconId)),
      onJoined: () => unawaited(_load()),
    );
  }
}
