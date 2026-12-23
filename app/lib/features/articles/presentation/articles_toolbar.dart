// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The formatting toolbar and block insertion for [_ArticlesScreenState].
extension _ArticlesToolbar on _ArticlesScreenState {
  /// The formatting tools. From 600dp a white pill under the header (the
  /// tablet and desktop mocks); on a phone a bar above the keyboard with a
  /// hairline over it (the phone mock's chip row). It scrolls sideways.
  Widget _toolbar({required bool phone}) {
    final colors = context.appColors;
    final tools = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: _tools(),
    );
    if (phone) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.hairline)),
        ),
        child: SafeArea(top: false, child: tools),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: colors.hairline),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppArticlesLayout.toolbarPadding),
          child: tools,
        ),
      ),
    );
  }

  /// The tools, following the block being edited: the style menu names its
  /// style, and the marks and block buttons on it show as selected.
  Widget _tools() {
    final active = _blocks.isEmpty || _active >= _blocks.length
        ? null
        : _blocks[_active];
    Widget build(BuildContext context) {
      final kind = active?.kind ?? ArticleBlockKind.paragraph;
      final marks = active?.controller.selectionMarks ?? const {};
      Widget mark(String name, IconData icon, ArticleMark value) => _tool(
        name,
        icon,
        () => _mark(value),
        selected: marks.contains(value),
      );
      Widget style(String name, IconData icon, ArticleBlockKind value) =>
          _tool(name, icon, () => _kind(value), selected: kind == value);
      return Row(
        children: [
          mark('Bold', Icons.format_bold, ArticleMark.bold),
          mark('Italic', Icons.format_italic, ArticleMark.italic),
          mark('Underline', Icons.format_underlined, ArticleMark.underline),
          mark(
            'Strikethrough',
            Icons.format_strikethrough,
            ArticleMark.strikethrough,
          ),
          mark('Inline code', Icons.code, ArticleMark.code),
          PopupMenuButton<ArticleBlockKind>(
            tooltip: 'Text style',
            onSelected: _kind,
            itemBuilder: (_) => [
              for (final value in const [
                ArticleBlockKind.heading1,
                ArticleBlockKind.heading2,
                ArticleBlockKind.paragraph,
              ])
                PopupMenuItem(
                  value: value,
                  child: AppMenuItemRow(
                    icon: switch (value) {
                      ArticleBlockKind.heading1 => Icons.title,
                      ArticleBlockKind.heading2 => Icons.text_fields,
                      _ => Icons.notes,
                    },
                    label: _kindLabel(value),
                    selected: kind == value,
                  ),
                ),
            ],
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _kindLabel(kind),
                      key: const ValueKey('article-style-label'),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
          style('Quote', Icons.format_quote, ArticleBlockKind.quote),
          style(
            'Bulleted list',
            Icons.format_list_bulleted,
            ArticleBlockKind.bulletedListItem,
          ),
          style(
            'Numbered list',
            Icons.format_list_numbered,
            ArticleBlockKind.numberedListItem,
          ),
          _tool('Link', Icons.link, _link),
          PopupMenuButton<ArticleBlockKind>(
            tooltip: 'Insert',
            onSelected: _insertBlock,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: ArticleBlockKind.divider,
                child: AppMenuItemRow(
                  icon: Icons.horizontal_rule,
                  label: 'Divider',
                ),
              ),
              PopupMenuItem(
                value: ArticleBlockKind.code,
                child: AppMenuItemRow(icon: Icons.code, label: 'Code'),
              ),
              if (_imagesEnabled(listen: false))
                PopupMenuItem(
                  value: ArticleBlockKind.image,
                  child: AppMenuItemRow(
                    icon: Icons.image_outlined,
                    label: 'Image',
                  ),
                ),
            ],
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [Text('Insert'), Icon(Icons.arrow_drop_down)],
                ),
              ),
            ),
          ),
        ],
      );
    }

    // The selection moves without an edit: follow it.
    return active == null
        ? Builder(builder: build)
        : ListenableBuilder(
            listenable: active.controller,
            builder: (c, _) => build(c),
          );
  }

  Widget _tool(
    String name,
    IconData icon,
    VoidCallback action, {
    bool? selected,
  }) => IconButton(
    tooltip: name,
    onPressed: action,
    isSelected: selected,
    icon: Icon(icon),
    selectedIcon: Icon(icon, color: context.appColors.accentText),
    style: selected == true
        ? IconButton.styleFrom(
            backgroundColor: context.appColors.accentText.withValues(
              alpha: .12,
            ),
          )
        : null,
  );

  void _mark(ArticleMark mark) {
    if (_blocks.isEmpty || !_blocks[_active].controller.format(mark: mark)) {
      showAppSnack(context, 'Select text to apply formatting.');
    }
  }

  /// Restyles the block being edited as [kind]; a quote or list button on a
  /// block already of that kind turns it back into body text.
  void _kind(ArticleBlockKind kind) {
    if (_blocks.isEmpty) return;
    // Restyling an image or an unknown block would drop its media or content.
    final block = _blocks[_active];
    final current = block.kind;
    if (current == ArticleBlockKind.image ||
        current == ArticleBlockKind.unknown ||
        current == ArticleBlockKind.divider) {
      return;
    }
    final toggle =
        kind == ArticleBlockKind.quote ||
        kind == ArticleBlockKind.bulletedListItem ||
        kind == ArticleBlockKind.numberedListItem;
    setState(
      () => block.kind = toggle && current == kind
          ? ArticleBlockKind.paragraph
          : kind,
    );
    _changed();
    // A newline typed before the restyle continues the list now.
    _splitOnNewline(block);
  }

  /// The editor's keyboard shortcuts: Ctrl (Cmd on Apple) with B, I, U for
  /// the marks, Shift+X for strikethrough, E for inline code and K for a
  /// link.
  Map<ShortcutActivator, VoidCallback> _editorShortcuts() {
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    SingleActivator key(LogicalKeyboardKey key, {bool shift = false}) =>
        SingleActivator(key, control: !apple, meta: apple, shift: shift);
    return {
      key(LogicalKeyboardKey.keyB): () => _mark(ArticleMark.bold),
      key(LogicalKeyboardKey.keyI): () => _mark(ArticleMark.italic),
      key(LogicalKeyboardKey.keyU): () => _mark(ArticleMark.underline),
      key(LogicalKeyboardKey.keyX, shift: true): () =>
          _mark(ArticleMark.strikethrough),
      key(LogicalKeyboardKey.keyE): () => _mark(ArticleMark.code),
      key(LogicalKeyboardKey.keyK): () => unawaited(_link()),
    };
  }

  /// Enter in a list item continues the list: the text after the caret
  /// becomes the next item. Enter on an empty item ends the list (the item
  /// becomes body text). Enter in a heading starts body text after it.
  void _splitOnNewline(_EditableBlock block) {
    final kind = block.kind;
    final list =
        kind == ArticleBlockKind.bulletedListItem ||
        kind == ArticleBlockKind.numberedListItem;
    final heading =
        kind == ArticleBlockKind.heading1 || kind == ArticleBlockKind.heading2;
    if (!list && !heading) return;
    final controller = block.controller;
    final at = controller.text.indexOf('\n');
    final index = _blocks.indexOf(block);
    if (at < 0 || index < 0) return;
    if (list && controller.text.trim().isEmpty) {
      controller.replaceRuns(const []);
      setState(() => block.kind = ArticleBlockKind.paragraph);
      _changed();
      return;
    }
    final (before, after) = controller.splitAround(at);
    controller.replaceRuns(before);
    final next = _EditableBlock(
      ArticleBlock(kind: list ? kind : ArticleBlockKind.paragraph, runs: after),
      _changed,
    );
    setState(() {
      _blocks.insert(index + 1, next);
      _active = index + 1;
    });
    _changed();
    next.controller.selection = const TextSelection.collapsed(offset: 0);
    _focusBlock(next);
    // A pasted run of lines: each one an item.
    if (next.controller.text.contains('\n')) _splitOnNewline(next);
  }

  /// Puts the caret in [block] once it is laid out.
  void _focusBlock(_EditableBlock block) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _blocks.contains(block)) block.focus.requestFocus();
    });
  }

  /// Whether the author may insert images (`article_images`). Off, existing
  /// image and unknown blocks still show and save unchanged.
  bool _imagesEnabled({bool listen = true}) {
    try {
      return listen
          ? isFeatureEnabled(context, kFeatureArticleImages)
          : featureEnabledSnapshot(context, kFeatureArticleImages);
    } on ProviderNotFoundException {
      return false;
    }
  }

  /// Picks one image and uploads it through the post upload path. While it
  /// uploads, a card after the current block shows its progress and Cancel;
  /// once ready it becomes an image block there. The editor stays usable.
  Future<void> _insertImage() async {
    if (_record == null) return;
    final images =
        _blocks.where((b) => b.kind == ArticleBlockKind.image).length +
        _imageUploads.length;
    if (images >= articleMaxImages) {
      setState(
        () => _error =
            'You can add up to $articleMaxImages images to an article.',
      );
      return;
    }
    final articleId = _record!.draft.id;
    final picker = context.read<ImagePickerService>();
    final processor = context.read<ImageProcessor>();
    final after = _blocks.isEmpty ? null : _blocks[_active];
    try {
      final files = await picker.pickImages(limit: 1);
      if (files.isEmpty || !mounted) return;
      final image = await processor.process(files.single, ImagePurpose.post);
      if (!mounted || _record?.draft.id != articleId) return;
      final pending = _PendingImage(
        job: UploadJob(id: const Uuid().v4(), image: image),
        after: after,
      );
      setState(() => _imageUploads.add(pending));
      await _uploadImage(pending);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    }
  }

  /// Uploads [pending] (again, after a failure) and puts it in the article.
  Future<void> _uploadImage(_PendingImage pending) async {
    final articleId = _record?.draft.id;
    bool wanted() =>
        mounted &&
        !pending.cancelled &&
        _imageUploads.contains(pending) &&
        _record?.draft.id == articleId;
    _imageUploader ??= MediaUploader(
      repository: context.read<MediaRepository>(),
    );
    setState(() {
      pending.failure = null;
      pending.progress = 0;
    });
    try {
      final outcomes = await _imageUploader!.upload(
        purpose: MediaPurpose.MEDIA_PURPOSE_POST,
        jobs: [pending.job],
        onProgress: (_, progress) {
          if (wanted()) setState(() => pending.progress = progress);
        },
        stillWanted: wanted,
      );
      if (!wanted()) return;
      final outcome = outcomes.single;
      if (outcome.status != UploadOutcomeStatus.ready) {
        setState(
          () => pending.failure = outcome.status == UploadOutcomeStatus.rejected
              ? 'This image could not be used. Remove it and choose another.'
              : 'Upload failed.',
        );
        return;
      }
      setState(() {
        _imageUploads.remove(pending);
        _imageThumbs[outcome.mediaId] = pending.job.image.thumbBytes;
        final anchor = pending.after;
        final at = anchor == null
            ? 0
            : _blocks.contains(anchor)
            ? _blocks.indexOf(anchor) + 1
            : _blocks.length;
        _blocks.insert(
          at,
          _EditableBlock(
            ArticleBlock(
              kind: ArticleBlockKind.image,
              mediaId: outcome.mediaId,
            ),
            _changed,
          ),
        );
        _active = at;
      });
      _changed();
    } on UploadInterruptedException {
      // Cancelled, or the editor moved on: nothing to show.
    } catch (error) {
      if (wanted()) setState(() => pending.failure = _message(error));
    }
  }

  /// Stops [pending] (a request already sent is not recalled; its result is
  /// dropped) and takes its card away.
  void _cancelImage(_PendingImage pending) {
    pending.cancelled = true;
    setState(() => _imageUploads.remove(pending));
  }

  /// Inserts a block of [kind] after the one being edited and puts the
  /// caret in it; after a divider, body text to keep writing in.
  void _insertBlock(ArticleBlockKind kind) {
    if (kind == ArticleBlockKind.image) {
      unawaited(_insertImage());
      return;
    }
    final block = _EditableBlock(ArticleBlock(kind: kind), _changed);
    var focus = block;
    setState(() {
      final at = _blocks.isEmpty ? 0 : math.min(_active + 1, _blocks.length);
      _blocks.insert(at, block);
      _active = at;
      if (kind == ArticleBlockKind.divider) {
        final next = at + 1 < _blocks.length ? _blocks[at + 1] : null;
        if (next == null || next.kind == ArticleBlockKind.divider) {
          focus = _EditableBlock(
            ArticleBlock(kind: ArticleBlockKind.paragraph),
            _changed,
          );
          _blocks.insert(at + 1, focus);
        } else {
          focus = next;
        }
        _active = _blocks.indexOf(focus);
      }
    });
    _changed();
    _focusBlock(focus);
  }

  /// "Add paragraph": body text at the end of the article, with the caret.
  void _append(ArticleBlockKind kind) {
    final block = _EditableBlock(ArticleBlock(kind: kind), _changed);
    setState(() {
      _blocks.add(block);
      _active = _blocks.length - 1;
    });
    _changed();
    _focusBlock(block);
  }

  Future<void> _link() async {
    if (_blocks.isEmpty || _active >= _blocks.length) return;
    final block = _blocks[_active];
    final controller = block.controller;
    if (!controller.selection.isValid || controller.selection.isCollapsed) {
      showAppSnack(context, 'Select text to add a link.');
      return;
    }
    final selection = controller.selection;
    final choice = await showAppDialog<_LinkChoice>(
      context: context,
      maxWidth: AppSize.alertDialogMax,
      builder: (_) => _LinkDialog(
        initial:
            controller.selectedLink ??
            normalizeArticleLink(selection.textInside(controller.text)),
        canRemove: controller.selectedLink != null,
      ),
    );
    // The block may have been removed, or the text edited, meanwhile.
    if (choice == null || !mounted || !_blocks.contains(block)) return;
    if (selection.end > controller.text.length) return;
    controller.selection = selection;
    if (choice.remove) {
      controller.format(removeLink: true);
    } else {
      controller.format(link: choice.url);
    }
  }
}
