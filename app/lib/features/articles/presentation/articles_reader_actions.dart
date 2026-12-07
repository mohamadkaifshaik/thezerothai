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
              onPressed: () => context.go(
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
        if (record != null && !record.published)
          ..._draftActions(phone: true, read: read),
      ],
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
