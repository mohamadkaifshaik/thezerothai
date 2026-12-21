// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// The editor page for [_ArticlesScreenState].
extension _ArticlesEditor on _ArticlesScreenState {
  Widget _editor() {
    if (_blockedDraft case final problem?) {
      final discard = problem.discard;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Couldn’t read the local draft. Your device copy is unchanged.',
              ),
              TextButton(onPressed: () => _load(), child: const Text('Retry')),
              if (discard != null)
                TextButton(
                  onPressed: () async {
                    final confirmed = await showAppMaterialDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Discard local draft?'),
                        content: const Text(
                          'This permanently removes the unreadable copy from this device.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Discard'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true ||
                        !mounted ||
                        _blockedDraft != problem) {
                      return;
                    }
                    try {
                      await discard();
                    } catch (_) {
                      // Read again so a failed discard keeps the editor protected.
                    }
                    if (mounted) await _load();
                  },
                  child: const Text('Discard local draft'),
                ),
            ],
          ),
        ),
      );
    }
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final theme = Theme.of(context);
    final cover = _coverBytes != null
        ? LayoutBuilder(
            builder: (context, constraints) {
              final px =
                  constraints.maxWidth.isFinite && constraints.maxWidth > 0
                  ? (constraints.maxWidth *
                            MediaQuery.devicePixelRatioOf(context))
                        .round()
                  : null;
              return Image.memory(
                _coverBytes!,
                cacheWidth: px != null && px > 0 ? px : null,
                fit: BoxFit.cover,
              );
            },
          )
        : _record!.coverUrl.isNotEmpty && _coverMediaId != null
        ? LayoutBuilder(
            builder: (context, constraints) {
              final px =
                  constraints.maxWidth.isFinite && constraints.maxWidth > 0
                  ? (constraints.maxWidth *
                            MediaQuery.devicePixelRatioOf(context))
                        .round()
                  : null;
              return CachedNetworkImage(
                imageUrl: _record!.coverUrl,
                cacheKey: stableMediaCacheKey(_record!.coverUrl),
                imageRenderMethodForWeb: kMediaRenderMethodForWeb,
                memCacheWidth: px != null && px > 0 ? px : null,
                fit: BoxFit.cover,
                placeholder: (_, _) =>
                    ColoredBox(color: theme.colorScheme.surfaceContainerHigh),
                errorWidget: (_, _, _) =>
                    const Center(child: Icon(Icons.broken_image_outlined)),
              );
            },
          )
        : null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppArticlesLayout.gutter,
            AppSpacing.sm,
            AppArticlesLayout.gutter,
            0,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Article · Draft'.toUpperCase(),
                  style: AppTextStyles.eyebrow(theme)
                      .copyWith(color: context.appColors.accentText),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  _saving
                      ? 'Saving…'
                      : _dirty
                      ? 'Unsaved changes'
                      : 'Saved',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
        if (!phone) _toolbar(phone: false),
        Expanded(
          child: CallbackShortcuts(
            bindings: _editorShortcuts(),
            child: _editorList(
              phone: phone,
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (cover != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      child: AspectRatio(aspectRatio: 5 / 2, child: cover),
                    )
                  // An update keeps the published cover.
                  else if (!_updating) ...[
                    ArticleCoverPlaceholder(
                      height: phone
                          ? AppArticlesLayout.phoneCoverHeight
                          : AppArticlesLayout.wideCoverHeight,
                      onTap: _coverUploading ? null : () => _cover(),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        'We recommend an image with a 5:2 aspect ratio for best results.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                  if (!_updating && (cover != null || _coverJob != null))
                    Wrap(
                      children: [
                        if (cover != null)
                          TextButton(
                            onPressed: _coverUploading ? null : () => _cover(),
                            child: const Text('Replace cover image'),
                          ),
                        if (_coverMediaId != null)
                          TextButton(
                            onPressed: _coverUploading
                                ? null
                                : () {
                                    setState(() {
                                      _coverMediaId = null;
                                      _coverBytes = null;
                                      _coverJob = null;
                                    });
                                    _changed();
                                  },
                            child: const Text('Remove cover image'),
                          ),
                        if (_coverJob != null && _coverMediaId == null)
                          TextButton(
                            onPressed: _coverUploading
                                ? null
                                : () => _cover(retry: true),
                            child: const Text('Retry cover upload'),
                          ),
                      ],
                    ),
                  if (_coverUploading)
                    Padding(
                      key: const ValueKey('article-cover-upload'),
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Row(
                        children: [
                          Expanded(
                            child: LinearProgressIndicator(
                              value: _coverProgress > 0 ? _coverProgress : null,
                              semanticsLabel: 'Cover upload',
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          TextButton(
                            onPressed: _cancelCover,
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _title,
                    builder: (context, value, field) =>
                        ArticleTextDirectionality(
                          text: value.text,
                          child: field!,
                        ),
                    child: TextField(
                      key: const Key('article-title'),
                      controller: _title,
                      maxLength: articleMaxTitleCodePoints,
                      // One line that wraps: Enter goes on to the text,
                      // and a pasted line break becomes a space.
                      maxLines: null,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [_singleLine],
                      onSubmitted: (_) {
                        final first = _blocks
                            .where(
                              (b) =>
                                  b.kind != ArticleBlockKind.image &&
                                  b.kind != ArticleBlockKind.divider &&
                                  b.kind != ArticleBlockKind.unknown,
                            )
                            .firstOrNull;
                        if (first != null) {
                          first.focus.requestFocus();
                        }
                      },
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontSize: phone
                            ? AppArticlesLayout.phoneTitle
                            : AppArticlesLayout.wideTitle,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Add a title',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (phone) _toolbar(phone: true),
      ],
    );
  }
}
