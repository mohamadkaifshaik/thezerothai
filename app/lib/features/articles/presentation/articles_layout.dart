// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The header and the page-with-library layout for [_ArticlesScreenState].
extension _ArticlesLayout on _ArticlesScreenState {
  /// The header's words: what the page is over one quieter line. The library
  /// keeps its plain title.
  Widget _headerTitle({required bool phone, required bool read}) {
    final record = _record;
    if (widget.reader) {
      final name = record == null
          ? ''
          : record.authorName.isNotEmpty
          ? record.authorName
          : '@${record.authorHandle}';
      return _twoLines(record?.draft.title ?? 'Article', name);
    }
    if (record == null) return const Text('Articles');
    if (read) return _twoLines('Preview', 'Only you can see this');
    return ValueListenableBuilder<int>(
      valueListenable: _words,
      builder: (context, count, _) => phone
          ? Text(
              '$count words',
              maxLines: 1,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          : _twoLines('Article', 'Draft · $count words'),
    );
  }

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
    if (_previewChoiceInHeader(context)) ...[
      SizedBox(width: 260, child: _previewChoice(cardLabel: 'Feed card')),
      AppIconButton(
        icon: Icons.open_in_full,
        tooltip: 'Focus mode',
        onPressed: () => unawaited(
          _navigate(
            '${AppRouter.articleEditPath(_record!.draft.id)}/preview/focus',
          ),
        ),
      ),
    ],
    _publishButton(),
  ];

  /// Of the editor: Preview, Publish and Focus mode. From 600dp they sit in
  /// the header as pills and an icon; on a phone only Publish does, and the
  /// other two go into a menu so the header fits at 320dp with large text.
  List<Widget> _draftActions({required bool phone}) {
    final id = _record!.draft.id;
    // Preview waits for uploads: the page it opens has no editor to take
    // them in.
    final canPreview =
        !(_saving ||
            _publishing ||
            _coverUploading ||
            _imageUploads.isNotEmpty);
    void preview() =>
        unawaited(_navigate('${AppRouter.articleEditPath(id)}/preview'));
    void focus() => unawaited(
      _navigate(
        '${AppRouter.articleEditPath(id)}${widget.focus ? '' : '/focus'}',
      ),
    );
    final publish = _publishButton();
    if (phone) {
      return [
        // At 200% text the pill wraps rather than push the menu off a 320 dp
        // screen: Back, the menu and the bar's padding take the other 108.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width - 108,
          ),
          child: publish,
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'More',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: preview,
              enabled: canPreview,
              child: AppMenuItemRow(
                icon: Icons.visibility_outlined,
                label: 'Preview',
                enabled: canPreview,
              ),
            ),
            PopupMenuItem(
              value: focus,
              child: AppMenuItemRow(
                icon: Icons.fullscreen,
                label: 'Focus mode',
              ),
            ),
          ],
        ),
      ];
    }
    return [
      AppPillButton(
        label: 'Preview',
        compact: true,
        variant: AppButtonVariant.outline,
        onPressed: canPreview ? preview : null,
      ),
      const SizedBox(width: AppSpacing.sm),
      publish,
      AppIconButton(
        icon: widget.focus ? Icons.fullscreen_exit : Icons.fullscreen,
        tooltip: 'Focus mode',
        onPressed: focus,
      ),
      const SizedBox(width: AppSpacing.sm),
    ];
  }

  /// [sides]: the window's safe-area insets on the tablet layout (zero
  /// elsewhere). There the library sits at the leading edge and the page at
  /// the trailing edge of the window, so each pads by its side's inset (a
  /// landscape phone's notch), and the library is the list pane of
  /// `C = W - insets`.
  Widget _withLibrary(
    BoxConstraints constraints,
    Widget page, {
    required bool tablet,
    required EdgeInsets sides,
    required bool rtl,
  }) {
    final body = KeyedSubtree(key: _bodyKey, child: page);
    final wide = articleLibraryShownAt(constraints.maxWidth, tablet: tablet);
    final libraryWidth = articleLibraryWidth(
      constraints.maxWidth - sides.horizontal,
      tablet: tablet,
    );
    final leadingInset = EdgeInsets.only(
      left: rtl ? 0 : sides.left,
      right: rtl ? sides.right : 0,
    );
    final trailingInset = EdgeInsets.only(
      left: rtl ? sides.left : 0,
      right: rtl ? 0 : sides.right,
    );
    Widget pad(EdgeInsets insets, Widget child) => insets == EdgeInsets.zero
        ? child
        : Padding(padding: insets, child: child);
    if (widget.articleId == null && wide && !_loading) {
      return Row(
        children: [
          pad(leadingInset, SizedBox(width: libraryWidth, child: body)),
          const VerticalDivider(width: 1),
          Expanded(child: pad(trailingInset, _writingWelcome())),
        ],
      );
    }
    final showLibrary =
        widget.articleId != null && !widget.reader && !widget.focus && wide;
    // Band B of the tablet layout: "Publish settings" above the library,
    // for a draft that can still be published.
    final record = _record;
    final settings =
        showLibrary &&
        tablet &&
        ShellBand.of(constraints.maxWidth) == ShellBand.expanded &&
        record != null &&
        !record.published;
    if (showLibrary && !_sideRequested) {
      _sideRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadSide());
      });
    }
    final library = _sideLoading
        ? const PostListSkeleton(
            mediaEvery: 0,
            semanticsLabel: 'Loading articles',
          )
        : _library();
    return showLibrary
        ? Row(
            children: [
              pad(
                leadingInset,
                SizedBox(
                  width: libraryWidth,
                  child: settings
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // At most a third of the pane (a landscape phone
                            // at large text): the settings scroll, the
                            // library keeps the rest.
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: constraints.maxHeight / 3,
                              ),
                              child: SingleChildScrollView(
                                child: _PublishSettings(
                                  policy: _publishPolicy(record),
                                  locked:
                                      record.publicationPending ||
                                      _retryOptions != null,
                                  canChooseReplyAudience:
                                      _repository.canChooseReplyAudience,
                                  onChanged: (value) =>
                                      setState(() => _policyChoice = value),
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(child: library),
                          ],
                        )
                      : library,
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: pad(trailingInset, body)),
            ],
          )
        : body;
  }
}
