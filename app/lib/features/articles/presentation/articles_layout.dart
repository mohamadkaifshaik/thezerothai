// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The header and the page-with-library layout for [_ArticlesScreenState].
extension _ArticlesLayout on _ArticlesScreenState {
  /// The header's words: what the page is over one quieter line. The library
  /// keeps its plain title.
  Widget _headerTitle({required bool phone, required bool read}) {
    final record = _record;
    if (widget.reader || (record?.published ?? false) && !_updating) {
      final name = record == null
          ? ''
          : record.authorName.isNotEmpty
          ? record.authorName
          : record.authorHandle.isEmpty
          ? ''
          : '@${record.authorHandle}';
      return _twoLines(record?.draft.title ?? 'Article', name);
    }
    if (record == null) return const Text('Articles');
    if (read) return _twoLines('Preview', 'Only you can see this');
    if (_updating) {
      return ValueListenableBuilder<int>(
        valueListenable: _changes,
        builder: (context, count, _) => _twoLines(
          'Editing a live article',
          count == 0
              ? 'No changes yet'
              : '${_changesText(count)} not published',
        ),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: _words,
      builder: (context, count, _) => _twoLines(
        'Draft',
        phone ? _saveState : '$_saveState, ${_wordsText(count)}',
      ),
    );
  }

  String get _saveState => _saving
      ? 'Saving…'
      : _dirty
      ? 'Unsaved changes'
      : 'Saved';

  String _wordsText(int count) => '$count ${count == 1 ? 'word' : 'words'}';

  Widget _twoLines(String title, String under) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        if (under.isNotEmpty)
          Text(
            under,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  AppPillButton _publishButton() => AppPillButton(
    label: 'Publish',
    compact: true,
    busy: _publishing,
    busySemanticsLabel: 'Publishing',
    // Enabled while something is missing: Publish then says what.
    onPressed: _saving || _publishing ? null : _publish,
  );

  /// Of the preview: the page or its card, Focus mode and Publish.
  List<Widget> _previewActions() => [
    if (_previewChoiceInHeader(context))
      SizedBox(width: 260, child: _previewChoice(cardLabel: 'Feed card')),
    if (_previewHeaderWide(context))
      AppIconButton(
        icon: DzIcons.expand,
        tooltip: 'Focus mode',
        onPressed: () => unawaited(
          _navigate(
            '${AppRouter.articleEditPath(_record!.draft.id)}/preview/focus',
          ),
        ),
      ),
    _publishButton(),
  ];

  /// Of the editor: Focus mode where there is room for it (a phone has it
  /// under its text style menu), Preview and Publish.
  List<Widget> _draftActions({required bool phone}) {
    final id = _record!.draft.id;
    // Preview waits for uploads: the page it opens has no editor to take
    // them in.
    final canPreview =
        !(_saving ||
            _publishing ||
            _coverUploading ||
            _imageUploads.isNotEmpty);
    return [
      if (!phone)
        AppIconButton(
          icon: DzIcons.expand,
          tooltip: 'Focus mode',
          onPressed: _openFocus,
        ),
      AppIconButton(
        icon: DzIcons.eye,
        tooltip: 'Preview',
        onPressed: canPreview
            ? () => unawaited(
                _navigate('${AppRouter.articleEditPath(id)}/preview'),
              )
            : null,
      ),
      // At 200% text the pill wraps rather than leave a 320 dp screen: Back,
      // Preview and the bar's padding take the other 108.
      ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width - 108,
        ),
        child: _publishButton(),
      ),
    ];
  }

  void _openFocus() => unawaited(
    _navigate('${AppRouter.articleEditPath(_record!.draft.id)}/focus'),
  );

  /// [page] under its [header], with the author's library beside it in a
  /// window wide enough for both. The page is the same element with and
  /// without the library, so its focus, selection and scroll stay.
  Widget _frame({required Widget? header, required Widget page}) {
    final detail = KeyedSubtree(
      key: _bodyKey,
      child: Column(
        children: [
          ?header,
          Expanded(child: page),
        ],
      ),
    );
    if (!_libraryShown(context)) return detail;
    final tablet = MediaQuery.sizeOf(context).width < AppBreakpoints.desktop;
    if (!_sideRequested) {
      _sideRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadSide());
      });
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: tablet
              ? AppArticlesLayout.libraryTablet
              : AppArticlesLayout.libraryDesktop,
          child: _libraryPane(),
        ),
        VerticalDivider(width: 1, color: context.appColors.hairline),
        Expanded(child: detail),
      ],
    );
  }

  /// The app's rail is beside the page. Not over the composer, where the only
  /// way out is Back.
  bool _framed(BuildContext context) => ShellGeometry.maybeOf(context) != null;

  bool _libraryShown(BuildContext context, {bool listen = true}) =>
      !widget.reader &&
      !widget.focus &&
      (listen
              ? MediaQuery.sizeOf(context).width
              : context
                    .getInheritedWidgetOfExactType<MediaQuery>()!
                    .data
                    .size
                    .width) >=
          AppBreakpoints.expanded;
}
