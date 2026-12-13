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
                  aspectRatio:
                      ref != null && ref.width > 0 && ref.height > 0
                      ? (ref.width / ref.height).clamp(0.75, 2.5)
                      : 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    child: ColoredBox(
                      color: colors.surfaceContainerHigh,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final px = constraints.maxWidth.isFinite &&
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
                            return CachedNetworkImage(
                              imageUrl: thumbUrl,
                              cacheKey: stableMediaCacheKey(thumbUrl),
                              imageRenderMethodForWeb: kMediaRenderMethodForWeb,
                              memCacheWidth: px != null && px > 0 ? px : null,
                              fit: BoxFit.contain,
                              placeholder: (_, _) => ColoredBox(
                                color: colors.surfaceContainerHigh,
                              ),
                              errorWidget: (_, _, _) =>
                                  const Icon(Icons.broken_image_outlined),
                            );
                          }
                          return const Center(
                            child: Icon(Icons.image_outlined),
                          );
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
    final removeButton = IconButton(
      tooltip: block.kind == ArticleBlockKind.image
          ? 'Remove image'
          : 'Remove block',
      onPressed: () => _removeBlock(index),
      icon: const Icon(Icons.close, size: AppIconSize.sm),
    );
    if (block.kind == ArticleBlockKind.image) {
      return _imageEditor(index, block, removeButton);
    }
    final textBlock =
        block.kind != ArticleBlockKind.divider &&
        block.kind != ArticleBlockKind.unknown;
    // A text block's remove button shows only on the block being edited or
    // under the mouse, so a stray tap beside the text never removes it; its
    // room is kept, so the text does not reflow. Nothing to remove when the
    // article is a single empty paragraph.
    final soleEmpty =
        _blocks.length == 1 && textBlock && block.controller.text.isEmpty;
    final removeShown =
        !soleEmpty &&
        (!textBlock || _active == index || _hoveredBlock == index);
    return MouseRegion(
      onEnter: (_) {
        if (_hoveredBlock != index) setState(() => _hoveredBlock = index);
      },
      onExit: (_) {
        if (_hoveredBlock == index) setState(() => _hoveredBlock = null);
      },
      child: _blockRow(
        index,
        block,
        number,
        Visibility(
          visible: removeShown,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: removeButton,
        ),
      ),
    );
  }

  Widget _blockRow(
    int index,
    _EditableBlock block,
    int number,
    Widget removeButton,
  ) {
    // The block reads in its own text's direction, updated as it is typed.
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: block.controller,
      builder: (context, value, row) =>
          ArticleTextDirectionality(text: value.text, child: row!),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (block.kind == ArticleBlockKind.bulletedListItem) const Text('• '),
          if (block.kind == ArticleBlockKind.numberedListItem)
            Text('$number. '),
          Expanded(
            child: block.kind == ArticleBlockKind.divider
                ? const Divider()
                : block.kind == ArticleBlockKind.unknown
                ? Text(
                    'Content this app cannot edit. It is kept as it is.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                : Focus(
                    onFocusChange: (focused) {
                      if (focused) _activate(index);
                    },
                    child: TextField(
                      key: ValueKey(block),
                      controller: block.controller,
                      focusNode: block.focus,
                      onChanged: (_) => _splitOnNewline(block),
                      maxLines: null,
                      style: _blockStyle(context, block.kind),
                      decoration: InputDecoration(
                        hintText: index == 0
                            ? 'Start writing'
                            : 'Continue writing',
                        border: InputBorder.none,
                        filled: false,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
          ),
          removeButton,
        ],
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
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: SizedBox.square(
                dimension: 56,
                child: Image.memory(
                  pending.job.image.thumbBytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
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
              TextButton(
                onPressed: () => _cancelImage(pending),
                child: const Text('Cancel'),
              )
            else ...[
              TextButton(
                onPressed: () => unawaited(_uploadImage(pending)),
                child: const Text('Retry'),
              ),
              TextButton(
                onPressed: () => _cancelImage(pending),
                child: const Text('Remove'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The editor's page as a list built lazily: the header (cover and
  /// title), one item per block and per uploading image (its card where the
  /// image will go), then "Add paragraph". Only what is near the screen is
  /// built and laid out, so a long article stays smooth to type in. Items are
  /// keyed by their block, so inserting or removing one keeps the others'
  /// state.
  Widget _editorList({required bool phone, required Widget header}) {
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
    items.add(_EditorItem.addParagraph);
    final itemIndex = {for (final (i, item) in items.indexed) item: i};
    return ListView.builder(
      key: const ValueKey('article-editor-list'),
      // A screen or two past the edges stays built, so a short article is
      // whole and scrolling a long one never shows a block being built.
      scrollCacheExtent: const ScrollCacheExtent.pixels(1500),
      itemCount: items.length,
      findChildIndexCallback: (key) =>
          key is ObjectKey ? itemIndex[key.value] : null,
      itemBuilder: (context, index) {
        final item = items[index];
        final child = switch (item) {
          _EditorItem.header => header,
          _EditorItem.addParagraph => Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppPillButton(
              label: 'Add paragraph',
              icon: Icons.add,
              compact: true,
              variant: AppButtonVariant.outline,
              onPressed: () => _append(ArticleBlockKind.paragraph),
            ),
          ),
          final _PendingImage pending => _pendingImageCard(pending),
          final _EditableBlock block => _blockEditor(
            blockIndex[block]!,
            number: numbers[blockIndex[block]!],
          ),
          _ => const SizedBox.shrink(),
        };
        return KeyedSubtree(
          key: ObjectKey(item),
          child: AppMainColumn(
            showVerticalBorders: !phone,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppArticlesLayout.gutter,
                index == 0 ? AppArticlesLayout.gutter : 0,
                AppArticlesLayout.gutter,
                index == items.length - 1 ? AppArticlesLayout.gutter : 0,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// The editor list's items that are not blocks.
enum _EditorItem { header, addParagraph }
