// ignore_for_file: invalid_use_of_protected_member

part of '../articles_screen.dart';

/// The formatting toolbar and block insertion for [_ArticlesScreenState].
extension _ArticlesToolbar on _ArticlesScreenState {
  /// The seven tools of every day, centred under the header from 600 dp and
  /// over the keyboard on a phone. The rest is under the text style menu.
  Widget _toolbar({required bool phone}) {
    final line = BorderSide(color: context.appColors.hairline);
    final images = _imagesEnabled();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: phone ? Border(top: line) : Border(bottom: line),
      ),
      child: SafeArea(
        top: false,
        bottom: phone,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: phone ? 6 : AppSpacing.md),
          child: Center(
            heightFactor: 1,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                label: 'Formatting',
                child: _onActiveBlock(
                  (active) => _tools(active, phone: phone, images: images),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [build] with the block being edited (null when there is none), again
  /// whenever its text or its selection changes.
  Widget _onActiveBlock(Widget Function(_EditableBlock? active) build) {
    final active = _blocks.isEmpty || _active >= _blocks.length
        ? null
        : _blocks[_active];
    return active == null
        ? build(null)
        : ListenableBuilder(
            listenable: active.controller,
            builder: (_, _) => build(active),
          );
  }

  Widget _tools(
    _EditableBlock? active, {
    required bool phone,
    required bool images,
  }) {
    final kind = active?.kind ?? ArticleBlockKind.paragraph;
    final marks = active?.controller.selectionMarks ?? const <ArticleMark>{};
    Widget mark(String name, ArticleMark value) => _tool(
      name,
      _letterOf(value),
      () => _mark(value),
      selected: marks.contains(value),
    );
    Widget style(String name, DzIconData icon, ArticleBlockKind value) =>
        _tool(name, _glyph(icon), () => _kind(value), selected: kind == value);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!phone) _styleMenu(kind, marks, phone: false),
        mark('Bold', ArticleMark.bold),
        mark('Italic', ArticleMark.italic),
        mark('Underline', ArticleMark.underline),
        _tool('Link', _glyph(DzIcons.link), _link),
        style('Bulleted list', DzIcons.list, ArticleBlockKind.bulletedListItem),
        style('Quote', DzIcons.quote, ArticleBlockKind.quote),
        if (images)
          _tool(
            'Add image',
            _glyph(DzIcons.image),
            () => _insertBlock(ArticleBlockKind.image),
          ),
        if (active != null &&
            active.kind != ArticleBlockKind.image &&
            active.kind != ArticleBlockKind.divider &&
            active.kind != ArticleBlockKind.unknown)
          DictationButton(
            controller: active.controller,
            builder: ({
              required icon,
              required tooltip,
              required on,
              required onPressed,
            }) => _tool(tooltip, _glyph(icon), onPressed, selected: on),
          ),
        if (phone) ...[
          _styleMenu(kind, marks, phone: true),
          _tool(
            'Hide keyboard',
            _glyph(DzIcons.chevronDown),
            () => FocusManager.instance.primaryFocus?.unfocus(),
          ),
        ],
      ],
    );
  }

  /// The style of the block being edited, and every tool that is not in view.
  Widget _styleMenu(
    ArticleBlockKind kind,
    Set<ArticleMark> marks, {
    required bool phone,
  }) {
    PopupMenuItem<VoidCallback> item(
      String label,
      DzIconData icon,
      VoidCallback action, {
      bool? selected,
    }) => PopupMenuItem(
      value: action,
      child: AppMenuItemRow(icon: icon, label: label, selected: selected),
    );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Text style',
      onSelected: (action) => action(),
      icon: phone ? const DzIcon(DzIcons.text, size: 21) : null,
      style: phone ? _toolStyle(selected: false) : null,
      itemBuilder: (_) => [
        for (final (value, icon) in const [
          (ArticleBlockKind.paragraph, DzIcons.text),
          (ArticleBlockKind.heading1, DzIcons.text),
          (ArticleBlockKind.heading2, DzIcons.text),
          (ArticleBlockKind.numberedListItem, DzIcons.list),
        ])
          item(
            _kindLabel(value),
            icon,
            () => _kind(value),
            selected: kind == value,
          ),
        const PopupMenuDivider(),
        item(
          'Strikethrough',
          DzIcons.strikethrough,
          () => _mark(ArticleMark.strikethrough),
          selected: marks.contains(ArticleMark.strikethrough),
        ),
        item(
          'Inline code',
          DzIcons.code,
          () => _mark(ArticleMark.code),
          selected: marks.contains(ArticleMark.code),
        ),
        const PopupMenuDivider(),
        item(
          'Code block',
          DzIcons.code,
          () => _insertBlock(ArticleBlockKind.code),
        ),
        item(
          'Divider',
          DzIcons.minus,
          () => _insertBlock(ArticleBlockKind.divider),
        ),
        if (phone && !_updating) ...[
          const PopupMenuDivider(),
          item('Focus mode', DzIcons.expand, _openFocus),
        ],
      ],
      child: phone
          ? null
          : AppFocusEdge(
              shape: const StadiumBorder(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: kMinInteractiveDimension,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.smd,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text(
                        _kindLabel(kind),
                        key: const ValueKey('article-style-label'),
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: AppTypeTokens.weightUi),
                      ),
                      const DzIcon(DzIcons.chevronDown, size: 16),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  static Widget _glyph(DzIconData icon) => DzIcon(icon, size: 21);

  /// Bold and underline are the letters themselves.
  static Widget _letterOf(ArticleMark mark) => switch (mark) {
    ArticleMark.italic => _glyph(DzIcons.italic),
    ArticleMark.underline => const _Letter(
      'U',
      decoration: TextDecoration.underline,
    ),
    _ => const _Letter('B', weight: AppTypeTokens.weightUi),
  };

  ButtonStyle _toolStyle({required bool selected}) => IconButton.styleFrom(
    fixedSize: const Size(AppArticlesLayout.tool, kMinInteractiveDimension),
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
    ),
    foregroundColor: selected
        ? context.appColors.accentText
        : Theme.of(context).colorScheme.onSurface,
    backgroundColor: selected ? context.appColors.tealTint : null,
  );

  Widget _tool(
    String name,
    Widget glyph,
    VoidCallback? action, {
    bool? selected,
  }) => IconButton(
    tooltip: name,
    onPressed: action,
    isSelected: selected,
    icon: glyph,
    style: _toolStyle(selected: selected == true),
  );

  /// Focus mode's tools: a dark pill that shows while text is selected.
  Widget _selectionTools() => _onActiveBlock((active) {
    final selection = active?.controller.selection;
    if (selection == null || !selection.isValid || selection.isCollapsed) {
      return const SizedBox.shrink();
    }
    final light = Theme.of(context).brightness == Brightness.light;
    Widget tool(String name, Widget glyph, VoidCallback action) => IconButton(
      tooltip: name,
      color: AppPalette.pearl,
      onPressed: action,
      icon: glyph,
    );
    return Padding(
      key: const ValueKey('article-selection-tools'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        14,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: light
              ? AppPalette.navy
              : Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tool(
                'Bold',
                _letterOf(ArticleMark.bold),
                () => _mark(ArticleMark.bold),
              ),
              tool(
                'Italic',
                _letterOf(ArticleMark.italic),
                () => _mark(ArticleMark.italic),
              ),
              tool(
                'Heading',
                const _Letter('H', weight: AppTypeTokens.weightDisplay),
                () => _kind(ArticleBlockKind.heading1),
              ),
              tool('Link', _glyph(DzIcons.link), _link),
              tool(
                'Quote',
                _glyph(DzIcons.quote),
                () => _kind(ArticleBlockKind.quote),
              ),
            ],
          ),
        ),
      ),
    );
  });

  void _mark(ArticleMark mark) {
    if (_blocks.isEmpty || !_blocks[_active].controller.format(mark: mark)) {
      showAppSnack(context, 'Select text to apply formatting.');
    }
  }

  /// Restyles the block being edited as [kind]; a heading, quote or list on a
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
        kind == ArticleBlockKind.heading1 ||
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

  /// A tap in the space under the text: the caret at its end, in a new
  /// paragraph when what stands there is not text.
  void _continueWriting() {
    final last = _blocks.lastOrNull;
    if (last != null &&
        last.kind != ArticleBlockKind.image &&
        last.kind != ArticleBlockKind.divider &&
        last.kind != ArticleBlockKind.code &&
        last.kind != ArticleBlockKind.unknown) {
      last.controller.selection = TextSelection.collapsed(
        offset: last.controller.text.length,
      );
      last.focus.requestFocus();
      return;
    }
    final block = _EditableBlock(
      ArticleBlock(kind: ArticleBlockKind.paragraph),
      _changed,
    );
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

/// A formatting tool drawn as its letter, in the colour of its button.
class _Letter extends StatelessWidget {
  const _Letter(
    this.letter, {
    this.weight = AppTypeTokens.weightBody,
    this.decoration,
  });

  final String letter;
  final FontWeight weight;
  final TextDecoration? decoration;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color;
    return ExcludeSemantics(
      child: Text(
        letter,
        textScaler: TextScaler.noScaling,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: AppFontSize.subheading,
          height: 1.2,
          color: color,
          fontWeight: weight,
          decoration: decoration,
          decorationColor: color,
        ),
      ),
    );
  }
}
