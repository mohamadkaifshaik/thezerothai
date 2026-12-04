part of 'articles_screen.dart';

extension _PhoneArticleActions on _ArticlesScreenState {
  /// The band behind the status bar over the phone reader: its colour and
  /// status bar style are the bar's, and it stays when the bar scrolls away.
  AppBar _phoneReaderBand() => AppBar(
    toolbarHeight: 0,
    automaticallyImplyLeading: false,
    elevation: 0,
    scrolledUnderElevation: 0,
    backgroundColor: _lightReader(context) ? AppPalette.pearl : null,
    foregroundColor: _readerInk(context),
  );

  AppBar _phoneReaderBar({required bool read}) {
    final record = _loading ? null : _record;
    final links = ShareLinksScope.maybeOf(context);
    final ink = _readerInk(context);
    return AppBar(
      // Under [_phoneReaderBand], in the body: it scrolls away.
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
            onPressed: _saving || _busy ? null : () => unawaited(_back()),
          ),
        ),
      ),
      title: const Text('Article'),
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.body,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      actions: [
        if (record != null && record.published) ...[
          if (context.read<BookmarksCubit?>() != null &&
              context.read<PostsRepository?>() != null &&
              context.select(
                (OnboardingBloc? bloc) =>
                    bloc?.state.enabledFeatures.contains(kFeatureBookmarks) ??
                    false,
              )) ...[
            _ArticleBookmark(
              key: ValueKey(record.postId),
              postId: record.postId,
            ),
            const SizedBox(width: AppArticleReader.toolbarGap),
          ],
          if (links != null)
            Builder(
              builder: (context) => _ArticleAction(
                label: 'Share article',
                symbol: _ArticleSymbol.share,
                color: ink,
                onPressed: () => unawaited(
                  showPostShareMenu(
                    context,
                    url: links.articleUrl(record.draft.id),
                    nativeShare: links.nativeShare,
                    anchor: targetRectOf(context),
                    title: 'Share article',
                  ),
                ),
              ),
            ),
          const SizedBox(width: AppArticleReader.toolbarInset),
        ],
        if (record != null && !record.published)
          ..._draftActions(phone: true, read: read),
      ],
    );
  }
}

class _ArticleBookmark extends StatefulWidget {
  const _ArticleBookmark({super.key, required this.postId});

  final String postId;

  @override
  State<_ArticleBookmark> createState() => _ArticleBookmarkState();
}

class _ArticleBookmarkState extends State<_ArticleBookmark> {
  late Future<PostView> _post = context.read<PostsRepository>().getPost(
    widget.postId,
  );

  @override
  Widget build(BuildContext context) {
    final color = _lightReader(context)
        ? AppPalette.tealText
        : context.appColors.accentText;
    return FutureBuilder<PostView>(
      future: _post,
      builder: (context, snapshot) {
        final view = snapshot.data;
        if (view == null) {
          return _ArticleAction(
            label: snapshot.hasError
                ? 'Retry loading bookmark'
                : 'Bookmark article',
            symbol: _ArticleSymbol.bookmark,
            color: color,
            onPressed: snapshot.hasError
                ? () => setState(() {
                    _post = context.read<PostsRepository>().getPost(
                      widget.postId,
                    );
                  })
                : null,
          );
        }
        return PostBookmarkBinding(
          target: widget.postId,
          view: view,
          builder: (saved, toggle) => _ArticleAction(
            label: saved ? 'Remove article bookmark' : 'Bookmark article',
            symbol: _ArticleSymbol.bookmark,
            color: color,
            selected: saved,
            onPressed: toggle,
          ),
        );
      },
    );
  }
}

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

enum _ArticleSymbol { back, bookmark, share }

class _ArticleAction extends StatelessWidget {
  const _ArticleAction({
    required this.label,
    required this.symbol,
    required this.color,
    this.selected,
    required this.onPressed,
  });

  final String label;
  final _ArticleSymbol symbol;
  final Color color;
  final bool? selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final iconSize = symbol == _ArticleSymbol.back ? 22.0 : 20.0;
    final icon = CustomPaint(
      size: Size.square(iconSize),
      painter: _ArticleActionPainter(symbol, color, selected == true),
    );
    return Semantics(
      selected: selected,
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
  const _ArticleActionPainter(this.symbol, this.color, this.filled);

  final _ArticleSymbol symbol;
  final Color color;
  final bool filled;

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
      case _ArticleSymbol.bookmark:
        path.moveTo(6, 3);
        path.lineTo(18, 3);
        path.lineTo(18, 21);
        path.lineTo(12, 17);
        path.lineTo(6, 21);
        path.close();
      case _ArticleSymbol.share:
        path.moveTo(12, 3);
        path.lineTo(12, 15);
        path.moveTo(7, 8);
        path.lineTo(12, 3);
        path.lineTo(17, 8);
        path.moveTo(5, 14);
        path.lineTo(5, 19);
        path.quadraticBezierTo(5, 21, 7, 21);
        path.lineTo(17, 21);
        path.quadraticBezierTo(19, 21, 19, 19);
        path.lineTo(19, 14);
    }
    final paint = Paint()..color = color;
    if (filled) canvas.drawPath(path, paint);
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
      symbol != oldDelegate.symbol ||
      color != oldDelegate.color ||
      filled != oldDelegate.filled;
}
