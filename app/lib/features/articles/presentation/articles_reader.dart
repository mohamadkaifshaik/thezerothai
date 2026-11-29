// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The reader view for [_ArticlesScreenState].
extension _ArticlesReader on _ArticlesScreenState {
  Widget _reader({required bool phone}) {
    final imagesOn = _imagesEnabled();
    final record = _record!;
    final theme = Theme.of(context);
    final content = Center(
      child: ConstrainedBox(
        // 680 on the tablet layout (the readable column), else 600.
        constraints: BoxConstraints(
          maxWidth: ShellGeometry.readableMaxWidth(context),
        ),
        child: Padding(
          padding: phone
              ? const EdgeInsets.fromLTRB(20, 18, 20, 30)
              : const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_record!.published)
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Text('Only you can view this unpublished Article.'),
                ),
              if (!phone && record.coverUrl.isNotEmpty)
                AspectRatio(
                  aspectRatio: 5 / 2,
                  child: Image.network(record.coverUrl, fit: BoxFit.cover),
                ),
              if (phone && record.draft.wordCount > 0) ...[
                Text(
                  '${(record.draft.wordCount / 200).ceil()} MIN READ',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: context.appColors.accentText,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                record.draft.title,
                style: phone
                    ? AppTextStyles.dzHeadlineM(theme)
                          .copyWith(letterSpacing: -.6)
                    : theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
              ),
              if (phone &&
                  (record.authorName.isNotEmpty ||
                      record.authorHandle.isNotEmpty)) ...[
                const SizedBox(height: 14),
                _phoneByline(record, theme),
              ] else if (record.authorName.isNotEmpty ||
                  record.authorHandle.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundImage: _record!.authorAvatar.isEmpty
                        ? null
                        : NetworkImage(_record!.authorAvatar),
                    child: _record!.authorAvatar.isEmpty
                        ? const Icon(Icons.person_outline)
                        : null,
                  ),
                  title: Text(_record!.authorName),
                  subtitle: Text('@${_record!.authorHandle}'),
                ),
              SizedBox(height: phone ? 18 : AppSpacing.lg),
              // The prose: at most [kArticleProseMax] a line, from the
              // start edge under the title (the column may be wider).
              LayoutBuilder(
                builder: (context, constraints) => Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: math.max(0, constraints.maxWidth - kArticleProseMax),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Unknown kinds (a newer server) are skipped, not shown.
                      for (final block in _record!.draft.blocks.where(
                        (b) => b.kind != ArticleBlockKind.unknown,
                      ))
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: block.kind == ArticleBlockKind.divider
                              ? const Divider()
                              : block.kind == ArticleBlockKind.image
                              ? ArticleImageBlock(
                                  block: block,
                                  media: _record!.images[block.mediaId],
                                  enabled: imagesOn,
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SelectableText.rich(
                                      TextSpan(
                                        style: _readerBlockStyle(
                                          context,
                                          block.kind,
                                          phone: phone,
                                        ),
                                        children: [
                                          if (block.kind ==
                                              ArticleBlockKind.bulletedListItem)
                                            const TextSpan(text: '• '),
                                          ...block.runs.map(
                                            (r) => TextSpan(
                                              text: r.text,
                                              style: articleRunStyle(r),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    for (final link
                                        in block.runs
                                            .map((r) => r.link)
                                            .whereType<String>()
                                            .toSet())
                                      TextButton(
                                        onPressed: () => launchUrl(
                                          Uri.parse(link),
                                          mode: LaunchMode.externalApplication,
                                        ),
                                        child: Text(link),
                                      ),
                                  ],
                                ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_record!.published && _record!.postId.isNotEmpty)
                TextButton(
                  onPressed: () => context.push('/post/${_record!.postId}'),
                  child: const Text('View conversation'),
                ),
            ],
          ),
        ),
      ),
    );
    final scrollView = SingleChildScrollView(
      child: phone && record.coverUrl.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Image.network(
                  record.coverUrl,
                  height: 210,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                content,
              ],
            )
          : content,
    );
    return phone
        ? _ArticleReadingProgress(
            key: ValueKey(record.draft.id),
            child: scrollView,
          )
        : scrollView;
  }

  Widget _phoneByline(ArticleRecord record, ThemeData theme) {
    final name = record.authorName.isEmpty
        ? '@${record.authorHandle}'
        : record.authorName;
    return Row(
      children: [
        AppAvatar(url: record.authorAvatar, name: name, radius: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Updated ${DateFormat.yMMMd().format(record.updatedAt.toLocal())}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

TextStyle? _readerBlockStyle(
  BuildContext context,
  ArticleBlockKind kind, {
  required bool phone,
}) {
  final style = _blockStyle(context, kind);
  if (!phone) return style;
  return switch (kind) {
    ArticleBlockKind.heading1 || ArticleBlockKind.heading2 => style?.copyWith(
      fontFamily: AppFonts.body,
      fontSize: 20,
      fontWeight: FontWeight.w800,
    ),
    ArticleBlockKind.quote => style?.copyWith(fontSize: 18, height: 27 / 18),
    ArticleBlockKind.code => style,
    _ => style?.copyWith(fontSize: 17, height: 27 / 17),
  };
}

class _ArticleReadingProgress extends StatefulWidget {
  const _ArticleReadingProgress({super.key, required this.child});

  final Widget child;

  @override
  State<_ArticleReadingProgress> createState() =>
      _ArticleReadingProgressState();
}

class _ArticleReadingProgressState extends State<_ArticleReadingProgress> {
  double _progress = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: _progress,
          minHeight: 3,
          color: AppPalette.teal,
          semanticsLabel: 'Reading progress',
        ),
        Expanded(
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (event) {
              if (event.depth != 0 || event.metrics.maxScrollExtent <= 0) {
                return false;
              }
              final progress =
                  (event.metrics.pixels / event.metrics.maxScrollExtent).clamp(
                    0.0,
                    1.0,
                  );
              if (progress != _progress) setState(() => _progress = progress);
              return false;
            },
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
