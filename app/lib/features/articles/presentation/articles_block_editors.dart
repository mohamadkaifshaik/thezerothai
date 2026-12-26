// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The editable block widgets for [_ArticlesScreenState].
extension _ArticlesBlockEditors on _ArticlesScreenState {
  /// An inserted image: its picture (thumbnail), alt text and caption.
  Widget _imageEditor(int index, _EditableBlock block, Widget removeButton) {
    final colors = Theme.of(context).colorScheme;
    final ref = _record?.images[block.mediaId];
    final bytes = _imageThumbs[block.mediaId];
    final thumbUrl = ref == null
        ? ''
        : (ref.thumbUrl.isNotEmpty ? ref.thumbUrl : ref.url);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          alignment: AlignmentDirectional.topEnd,
          children: [
            SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: 96,
                  maxHeight: 240,
                ),
                child: AspectRatio(
                  aspectRatio: ref != null && ref.width > 0 && ref.height > 0
                      ? (ref.width / ref.height).clamp(0.75, 2.5)
                      : 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    child: ColoredBox(
                      color: colors.surfaceContainerHigh,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final px =
                              constraints.maxWidth.isFinite &&
                                  constraints.maxWidth > 0
                              ? (constraints.maxWidth *
                                        MediaQuery.devicePixelRatioOf(context))
                                    .round()
                              : null;
                          if (bytes != null) {
                            return Image.memory(
                              bytes,
                              cacheWidth: px != null && px > 0 ? px : null,
                              fit: BoxFit.contain,
                            );
                          }
                          if (thumbUrl.isNotEmpty) {
                            return AppNetworkImage(
                              thumbUrl,
                              fit: BoxFit.contain,
                              decodeWidth: px,
                            );
                          }
                          return const Center(child: DzIcon(DzIcons.image));
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Material(
                color: colors.surface,
                shape: const CircleBorder(),
                child: removeButton,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          minLines: 2,
          maxLines: 5,
          controller: block.alt,
          onTap: () => _activate(index),
          inputFormatters: [_CodePointLimit(articleMaxImageAltCodePoints)],
          decoration: const InputDecoration(
            labelText: 'Alt text (optional)',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpacing.sm,
          children: [
            Text(
              'Describe the image for people who cannot see it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: block.alt,
              builder: (_, value, _) => CharacterCounter(
                remaining:
                    articleMaxImageAltCodePoints - value.text.runes.length,
                limit: articleMaxImageAltCodePoints,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          minLines: 1,
          maxLines: 5,
          controller: block.caption,
          onTap: () => _activate(index),
          inputFormatters: [_CodePointLimit(articleMaxImageCaptionCodePoints)],
          decoration: const InputDecoration(labelText: 'Caption (optional)'),
        ),
      ],
    );
  }

  /// Makes block [index] the one the toolbar acts on (and shows its remove
  /// button).
  void _activate(int index) {
    if (_active != index) setState(() => _active = index);
  }

  /// [number]: the block's number in its numbered list (0 for other blocks).
  Widget _blockEditor(int index, {int number = 0}) {
    final block = _blocks[index];
    final removeButton = AppIconButton(
      icon: DzIcons.close,
      tooltip: block.kind == ArticleBlockKind.image
          ? 'Remove image'
          : 'Remove block',
      onPressed: () => _removeBlock(index),
    );
    if (block.kind == ArticleBlockKind.image) {
      return _imageEditor(index, block, removeButton);
    }
    final textBlock =
        block.kind != ArticleBlockKind.divider &&
        block.kind != ArticleBlockKind.unknown;
    if (textBlock) return _textEditor(index, block, number, removeButton);
    return Row(
      children: [
        Expanded(
          child: block.kind == ArticleBlockKind.divider
              ? const Divider()
              : Text(
                  'Content this app cannot edit. It is kept as it is.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
        ),
        removeButton,
      ],
    );
  }

  /// A block of text, drawn as the reader gets it. Its remove button shows
  /// only while it is empty and being edited, so a stray tap beside a
  /// paragraph never removes it.
  Widget _textEditor(
    int index,
    _EditableBlock block,
    int number,
    Widget removeButton,
  ) {
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final style = _textStyle(
      context,
      block.kind,
      wide: wide,
      focus: widget.focus,
    );
    final code = block.kind == ArticleBlockKind.code;
    // The block reads in its own text's direction, updated as it is typed.
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: block.controller,
      builder: (context, value, field) {
        final row = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (block.kind == ArticleBlockKind.bulletedListItem)
              Text('• ', style: style),
            if (block.kind == ArticleBlockKind.numberedListItem)
              Text('$number. ', style: style),
            Expanded(child: field!),
            if (_blocks.length > 1 && _active == index && value.text.isEmpty)
              // As tall as its line: the text around it does not move.
              SizedBox(
                width: kMinInteractiveDimension,
                height: style.fontSize! * style.height!,
                child: OverflowBox(
                  maxHeight: kMinInteractiveDimension,
                  child: removeButton,
                ),
              ),
          ],
        );
        return ArticleTextDirectionality(
          text: value.text,
          child: switch (block.kind) {
            ArticleBlockKind.quote => _quoted(row),
            ArticleBlockKind.code => DecoratedBox(
              decoration: _codeSurface(context),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: row,
              ),
            ),
            _ => row,
          },
        );
      },
      child: Focus(
        // The field inside is the one Tab stop.
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused) _activate(index);
        },
        child: TextField(
          key: ValueKey(block),
          controller: block.controller,
          focusNode: block.focus,
          onChanged: (_) => _splitOnNewline(block),
          maxLines: null,
          style: style,
          decoration: _bareField(
            index == 0
                ? 'Start writing'
                : code
                ? 'Code'
                : 'Continue writing',
            style,
          ),
        ),
      ),
    );
  }
}

/// The card of an image being uploaded ([_PendingImage]): its thumbnail and
/// progress with Cancel, or why it failed with Retry and Remove.
extension _ArticlesPendingImages on _ArticlesScreenState {
  Widget _pendingImageCard(_PendingImage pending) {
    final theme = Theme.of(context);
    final failure = pending.failure;
    return Padding(
      key: ValueKey('article-image-upload-${pending.job.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: AppSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.tag),
              child: SizedBox.square(
                dimension: 56,
                child: Image.memory(
                  pending.job.image.thumbBytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const DzIcon(DzIcons.image),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    failure ?? 'Uploading image\u2026',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: failure == null ? null : theme.colorScheme.error,
                    ),
                  ),
                  if (failure == null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    LinearProgressIndicator(
                      value: pending.progress > 0 ? pending.progress : null,
                      semanticsLabel: 'Image upload',
                      semanticsValue: '${(pending.progress * 100).round()}%',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            if (failure == null)
              AppPillButton(
                label: 'Cancel',
                variant: AppButtonVariant.text,
                onPressed: () => _cancelImage(pending),
              )
            else ...[
              AppPillButton(
                label: 'Retry',
                variant: AppButtonVariant.text,
                onPressed: () => unawaited(_uploadImage(pending)),
              ),
              AppPillButton(
                label: 'Remove',
                variant: AppButtonVariant.text,
                onPressed: () => _cancelImage(pending),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The editor's page as a list built lazily: the header (cover and
  /// title), one item per block and per uploading image (its card where the
  /// image will go), then the space under the text. Only what is near the screen is
  /// built and laid out, so a long article stays smooth to type in. Items are
  /// keyed by their block, so inserting or removing one keeps the others'
  /// state.
  Widget _editorList({required bool wide, required Widget header}) {
    final numbers = articleListNumbers(_blocks.map((b) => b.kind));
    final blockIndex = {for (final (i, b) in _blocks.indexed) b: i};
    final items = <Object>[_EditorItem.header];
    final placed = <_PendingImage>{};
    void uploadsAfter(_EditableBlock? anchor) {
      for (final pending in _imageUploads) {
        if (pending.after == anchor && placed.add(pending)) items.add(pending);
      }
    }

    uploadsAfter(null);
    for (final block in _blocks) {
      items.add(block);
      uploadsAfter(block);
    }
    // The block an upload followed was removed: at the end.
    for (final pending in _imageUploads) {
      if (placed.add(pending)) items.add(pending);
    }
    items.add(_EditorItem.space);
    final itemIndex = {for (final (i, item) in items.indexed) item: i};
    final gap = wide ? AppArticleReader.gapWide : AppArticleReader.gapPhone;
    bool listed(Object item) =>
        item is _EditableBlock &&
        (item.kind == ArticleBlockKind.bulletedListItem ||
            item.kind == ArticleBlockKind.numberedListItem);
    // As the reader spaces them: the items of one list stay together.
    double before(int index) {
      if (index == 0) return wide ? AppSpacing.lg : 16;
      final item = items[index];
      final previous = items[index - 1];
      return listed(item) &&
              listed(previous) &&
              (item as _EditableBlock).kind == (previous as _EditableBlock).kind
          ? AppSpacing.sm
          : gap;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // The reader's column; the space beside it still scrolls the page.
        final side = math.max(
          wide ? AppSpacing.lg : AppArticleReader.phoneGutter,
          (constraints.maxWidth - AppArticleReader.column) / 2,
        );
        return ListView.builder(
          key: const ValueKey('article-editor-list'),
          // A screen or two past the edges stays built, so a short article is
          // whole and scrolling a long one never shows a block being built.
          scrollCacheExtent: const ScrollCacheExtent.pixels(1500),
          padding: EdgeInsets.zero,
          itemCount: items.length,
          findChildIndexCallback: (key) =>
              key is ObjectKey ? itemIndex[key.value] : null,
          itemBuilder: (context, index) {
            final item = items[index];
            return KeyedSubtree(
              key: ObjectKey(item),
              child: Padding(
                padding: EdgeInsets.fromLTRB(side, before(index), side, 0),
                child: switch (item) {
                  _EditorItem.header => header,
                  _EditorItem.space => Semantics(
                    button: true,
                    label: 'Continue writing',
                    onTap: _continueWriting,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: const ValueKey('article-continue'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _continueWriting,
                      child: const SizedBox(height: 160),
                    ),
                  ),
                  final _PendingImage pending => _pendingImageCard(pending),
                  final _EditableBlock block => _blockEditor(
                    blockIndex[block]!,
                    number: numbers[blockIndex[block]!],
                  ),
                  _ => const SizedBox.shrink(),
                },
              ),
            );
          },
        );
      },
    );
  }
}

/// The editor list's items that are not blocks.
enum _EditorItem { header, space }
