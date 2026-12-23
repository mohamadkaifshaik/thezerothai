part of 'articles_screen.dart';

extension _ArticleReaderActions on _ArticlesScreenState {
  /// The band behind the status bar over the reader: its colour and status
  /// bar style are the bar's, and it stays when the bar scrolls away.
  AppBar _readerBand() => AppBar(
    toolbarHeight: 0,
    automaticallyImplyLeading: false,
    elevation: 0,
    scrolledUnderElevation: 0,
    backgroundColor: _lightReader(context) ? AppPalette.pearl : null,
    foregroundColor: _readerInk(context),
  );

  AppBar _readerBar({required bool read}) {
    final record = _loading ? null : _record;
    final ink = _readerInk(context);
    return AppBar(
      // Under [_readerBand], in the body: it scrolls away.
      primary: false,
      toolbarHeight: AppArticleReader.toolbarHeight,
      leadingWidth: AppArticleReader.toolbarInset + AppArticleReader.actionSize,
      titleSpacing: AppArticleReader.toolbarGap,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: _lightReader(context) ? AppPalette.pearl : null,
      foregroundColor: ink,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: ColoredBox(
          color: _readerRule(context),
          child: const SizedBox(height: 1, width: double.infinity),
        ),
      ),
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppArticleReader.toolbarInset,
        ),
        child: Center(
          child: _ArticleAction(
            label: MaterialLocalizations.of(context).backButtonTooltip,
            symbol: _ArticleSymbol.back,
            color: ink,
            onPressed: () => unawaited(_back()),
          ),
        ),
      ),
      title: const Text('Article'),
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.body,
        fontSize: AppFontSize.body,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      // Bookmark and Share are in the floating action pill.
      actions: [
        if (record != null &&
            record.published &&
            GoRouter.maybeOf(context) != null) ...[
          SizedBox.square(
            dimension: AppArticleReader.actionSize,
            child: IconButton(
              tooltip: widget.focus ? 'Exit focus mode' : 'Focus mode',
              color: ink,
              iconSize: 22,
              onPressed: () => context.replace(
                '${AppRouter.articlePath(record.draft.id)}'
                '${widget.focus ? '' : '/focus'}',
              ),
              icon: Icon(
                widget.focus ? Icons.fullscreen_exit : Icons.fullscreen,
              ),
            ),
          ),
          const SizedBox(width: AppArticleReader.toolbarInset),
        ],
        if (record != null && record.published) ?_readerMenu(record, ink),
        if (record != null && record.published)
          const SizedBox(width: AppArticleReader.toolbarInset),
        if (record != null && !record.published)
          ..._draftActions(phone: true, read: read),
      ],
    );
  }

  /// The reader's "More options": Copy link for everyone; Delete for the
  /// author; Report for anyone else (where reports are on). Null with no
  /// item to offer. While the article is being deleted, its progress.
  Widget? _readerMenu(ArticleRecord record, Color ink) {
    final id = record.draft.id;
    if (_deleting.contains(id)) {
      return const SizedBox.square(
        dimension: AppArticleReader.actionSize,
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: 'Deleting',
            ),
          ),
        ),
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
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<_ReaderAction>(
      key: const ValueKey('article-reader-menu'),
      tooltip: 'More options',
      iconColor: ink,
      iconSize: 22,
      onSelected: (action) => switch (action) {
        _ReaderAction.copyLink => unawaited(_copyArticleLink(shareUrl!)),
        _ReaderAction.edit => unawaited(_editPublished(record)),
        _ReaderAction.delete => unawaited(_delete(record)),
        _ReaderAction.report => unawaited(_reportArticle(record)),
      },
      itemBuilder: (_) => [
        if (shareUrl != null)
          const PopupMenuItem(
            value: _ReaderAction.copyLink,
            child: Text('Copy link'),
          ),
        if (canReport)
          const PopupMenuItem(
            value: _ReaderAction.report,
            child: Text('Report article'),
          ),
        if (mine)
          const PopupMenuItem(
            value: _ReaderAction.edit,
            child: Text('Edit article'),
          ),
        if (mine)
          PopupMenuItem(
            value: _ReaderAction.delete,
            child: Text('Delete', style: TextStyle(color: colors.error)),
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
          child: const FollowButton(articleReader: true),
        );
      },
    );
  }
}

enum _ArticleSymbol { back }

class _ArticleAction extends StatelessWidget {
  const _ArticleAction({
    required this.label,
    required this.symbol,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final _ArticleSymbol symbol;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final iconSize = symbol == _ArticleSymbol.back ? 22.0 : 20.0;
    final icon = CustomPaint(
      size: Size.square(iconSize),
      painter: _ArticleActionPainter(symbol, color),
    );
    return Semantics(
      child: SizedBox.square(
        dimension: AppArticleReader.actionSize,
        child: IconButton(
          tooltip: label,
          onPressed: onPressed,
          iconSize: iconSize,
          icon:
              symbol == _ArticleSymbol.back &&
                  Directionality.of(context) == TextDirection.rtl
              ? Transform.flip(flipX: true, child: icon)
              : icon,
        ),
      ),
    );
  }
}

class _ArticleActionPainter extends CustomPainter {
  const _ArticleActionPainter(this.symbol, this.color);

  final _ArticleSymbol symbol;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final path = Path();
    switch (symbol) {
      case _ArticleSymbol.back:
        path.moveTo(15, 6);
        path.lineTo(9, 12);
        path.lineTo(15, 18);
    }
    final paint = Paint()..color = color;
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArticleActionPainter oldDelegate) =>
      symbol != oldDelegate.symbol || color != oldDelegate.color;
}
