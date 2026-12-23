// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The header and the page-with-library layout for [_ArticlesScreenState].
extension _ArticlesLayout on _ArticlesScreenState {
  /// The header title. A draft in the editor shows its word count (the
  /// phone mock: the count alone; tablet and desktop: "Article" over
  /// "Draft · N words"); every other page keeps its plain title.
  Widget _headerTitle({required bool phone, required bool read}) {
    if (read || widget.reader || _record == null) {
      return Text(
        widget.reader
            ? 'Article'
            : widget.preview
            ? 'Preview'
            : 'Articles',
      );
    }
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ValueListenableBuilder<int>(
      valueListenable: _words,
      builder: (context, count, _) {
        final words = '$count words';
        if (phone) return Text(words, style: muted, maxLines: 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Article'),
            Text('Draft · $words', style: muted),
          ],
        );
      },
    );
  }

  /// Preview or Edit, Publish and Focus mode. From 600dp they sit in the
  /// header as pills and an icon; on a phone only Publish does, and the other
  /// two go into a menu so the header fits at 320dp with large text.
  List<Widget> _draftActions({required bool phone, required bool read}) {
    final id = _record!.draft.id;
    final preview = !read;
    final modeLabel = preview
        ? 'Preview'
        : _record!.publicationPending
        ? null
        : 'Edit';
    // Preview waits for uploads: the page it opens has no editor to take
    // them in.
    final modeEnabled =
        !preview ||
        !(_saving ||
            _publishing ||
            _coverUploading ||
            _imageUploads.isNotEmpty);
    void mode() => unawaited(
      _navigate(
        preview
            ? '${AppRouter.articleEditPath(id)}/preview'
            : AppRouter.articleEditPath(id),
      ),
    );
    void focus() => unawaited(
      _navigate(
        '${AppRouter.articleEditPath(id)}${widget.focus ? '' : '/focus'}',
      ),
    );
    final publish = AppPillButton(
      label: 'Publish',
      compact: true,
      busy: _publishing,
      busySemanticsLabel: 'Publishing',
      // Enabled while something is missing: Publish then says what.
      onPressed: _saving || _publishing ? null : _publish,
    );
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
            if (modeLabel != null)
              PopupMenuItem(
                value: mode,
                enabled: modeEnabled,
                child: AppMenuItemRow(
                  icon: Icons.visibility_outlined,
                  label: modeLabel,
                  enabled: modeEnabled,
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
      if (modeLabel != null)
        AppPillButton(
          label: modeLabel,
          compact: true,
          variant: AppButtonVariant.outline,
          onPressed: modeEnabled ? mode : null,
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
