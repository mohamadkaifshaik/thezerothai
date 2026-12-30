// ignore_for_file: invalid_use_of_protected_member

part of '../articles_screen.dart';

/// The editor page for [_ArticlesScreenState].
extension _ArticlesEditor on _ArticlesScreenState {
  Widget _editor() {
    if (_blockedDraft case final problem?) {
      final discard = problem.discard;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Couldn’t read the local draft. Your device copy is unchanged.',
              ),
              AppPillButton(
                label: 'Retry',
                variant: AppButtonVariant.text,
                onPressed: () => _load(),
              ),
              if (discard != null)
                AppPillButton(
                  label: 'Discard local draft',
                  variant: AppButtonVariant.text,
                  onPressed: () async {
                    final confirmed = await showAppAlertConfirm(
                      context,
                      title: 'Discard local draft?',
                      message: 'This permanently removes the unreadable copy from this device.',
                      confirmLabel: 'Discard',
                      destructive: true,
                    );
                    if (!confirmed || !mounted || _blockedDraft != problem) {
                      return;
                    }
                    try {
                      await discard();
                    } catch (_) {
                      // Read again so a failed discard keeps the editor protected.
                    }
                    if (mounted) await _load();
                  },
                ),
            ],
          ),
        ),
      );
    }
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final list = CallbackShortcuts(
      bindings: _editorShortcuts(),
      child: _editorList(
        wide: wide,
        header: _editorHead(wide: wide),
      ),
    );
    if (widget.focus) return _focusEditor(list, wide: wide);
    return Column(
      children: [
        if (wide) _toolbar(phone: false),
        Expanded(child: list),
        if (!wide) _toolbar(phone: true),
      ],
    );
  }

  /// Over the text: that the article is live, its cover and its title.
  Widget _editorHead({required bool wide}) {
    final gap = wide ? AppArticleReader.gapWide : AppArticleReader.gapPhone;
    final cover = widget.focus ? null : _editorCover();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        if (_updating) _liveNote(phone: !wide),
        ?cover,
        _titleField(wide: wide),
      ],
    );
  }

  Widget _titleField({required bool wide}) {
    final style = _titleStyle(context, wide: wide);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _title,
      builder: (context, value, field) =>
          ArticleTextDirectionality(text: value.text, child: field!),
      child: TextField(
        key: const Key('article-title'),
        controller: _title,
        maxLength: articleMaxTitleCodePoints,
        // The count shows only near the limit.
        buildCounter:
            (_, {required currentLength, required isFocused, maxLength}) =>
                maxLength != null && maxLength - currentLength <= 20
                ? Text('$currentLength/$maxLength')
                : null,
        // One line that wraps: Enter goes on to the text, and a pasted line
        // break becomes a space.
        maxLines: null,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.next,
        inputFormatters: [_singleLine],
        onSubmitted: (_) => _blocks
            .where(
              (b) =>
                  b.kind != ArticleBlockKind.image &&
                  b.kind != ArticleBlockKind.divider &&
                  b.kind != ArticleBlockKind.unknown,
            )
            .firstOrNull
            ?.focus
            .requestFocus(),
        style: style,
        decoration: _bareField('Add a title', style),
      ),
    );
  }

  /// The cover as the reader gets it, with Replace on it; where there is
  /// none, the place to add one. Null while a live article without a cover is
  /// edited: an update keeps the cover it was published with.
  Widget? _editorCover() {
    final bytes = _coverBytes;
    final url = _coverMediaId == null ? '' : _record!.coverUrl;
    final height = AppArticlesLayout.coverHeight(MediaQuery.sizeOf(context));
    final Widget? picture = bytes == null && url.isEmpty
        ? null
        : LayoutBuilder(
            builder: (context, constraints) {
              final px =
                  (constraints.maxWidth *
                          MediaQuery.devicePixelRatioOf(context))
                      .round();
              return bytes != null
                  ? Image.memory(
                      bytes,
                      cacheWidth: px > 0 ? px : null,
                      fit: BoxFit.cover,
                    )
                  : AppNetworkImage(url, expand: true, decodeWidth: px);
            },
          );
    if (picture == null && _updating) return null;
    void pick() => unawaited(_cover());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (picture == null)
          ArticleCoverPlaceholder(
            height: height,
            onTap: _coverUploading ? null : pick,
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(
                    image: true,
                    label: 'Cover image',
                    excludeSemantics: true,
                    child: picture,
                  ),
                  if (!_updating && !_coverUploading)
                    PositionedDirectional(
                      end: 10,
                      bottom: 10,
                      child: _CoverMenu(
                        onReplace: pick,
                        onRemove: _removeCover,
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_coverJob != null && _coverMediaId == null && !_coverUploading)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppPillButton(
              label: 'Retry cover upload',
              variant: AppButtonVariant.text,
              onPressed: () => unawaited(_cover(retry: true)),
            ),
          ),
        if (_coverUploading)
          Row(
            key: const ValueKey('article-cover-upload'),
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: _coverProgress > 0 ? _coverProgress : null,
                  semanticsLabel: 'Cover upload',
                ),
              ),
              AppPillButton(
                label: 'Cancel',
                variant: AppButtonVariant.text,
                onPressed: _cancelCover,
              ),
            ],
          ),
      ],
    );
  }

  void _removeCover() {
    setState(() {
      _coverMediaId = null;
      _coverBytes = null;
      _coverJob = null;
    });
    _changed();
  }

  /// Only the page: leave and Publish over it (gone while a phone's keyboard
  /// is up), the tools at the foot once there is text to use them on, and one
  /// quiet line with the words and whether they are saved.
  Widget _focusEditor(Widget list, {required bool wide}) {
    final theme = Theme.of(context);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(
      children: [
        if (wide || !typing)
          Padding(
            padding: wide
                ? const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: AppSpacing.md,
                  )
                : const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                AppIconButton(
                  icon: DzIcons.shrink,
                  tooltip: 'Leave focus mode',
                  onPressed: () => unawaited(_back()),
                ),
                const Spacer(),
                AppPillButton(
                  label: 'Publish',
                  variant: AppButtonVariant.text,
                  busy: _publishing,
                  busySemanticsLabel: 'Publishing',
                  onPressed: _saving || _publishing ? null : _publish,
                ),
              ],
            ),
          ),
        Expanded(child: list),
        _selectionTools(),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.md),
            child: ValueListenableBuilder<int>(
              valueListenable: _words,
              builder: (context, count, _) => Text(
                '${_wordsText(count)}, ${_saveState.toLowerCase()}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A field that is the page itself: no box, no lines, no space of its own.
InputDecoration _bareField(String hint, TextStyle? style) => InputDecoration(
  hintText: hint,
  hintStyle: style?.copyWith(color: null),
  isCollapsed: true,
  contentPadding: EdgeInsets.zero,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
);

/// "Replace" on a draft's cover: another picture, or none.
class _CoverMenu extends StatelessWidget {
  const _CoverMenu({required this.onReplace, required this.onRemove});

  final VoidCallback onReplace;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: 'Replace cover image',
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: onReplace,
        child: const AppMenuItemRow(
          icon: DzIcons.image,
          label: 'Choose another picture',
        ),
      ),
      PopupMenuItem(
        value: onRemove,
        child: const AppMenuItemRow(
          icon: DzIcons.trash,
          label: 'Remove cover image',
          destructive: true,
        ),
      ),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: AppFocusEdge(
          shape: const StadiumBorder(),
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              color: AppPalette.white,
              shape: StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 7,
                children: [
                  const DzIcon(DzIcons.image, size: 18, color: AppPalette.navy),
                  Text(
                    'Replace',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: AppTypeTokens.weightUi,
                      color: AppPalette.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
