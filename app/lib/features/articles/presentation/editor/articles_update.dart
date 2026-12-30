// ignore_for_file: invalid_use_of_protected_member

part of '../articles_screen.dart';

/// Editing a published article ([ArticlesScreen.update]) for
/// [_ArticlesScreenState]: the editor without autosave, whose Update replaces
/// the published title and body. The cover, caption and reply audience stay.
extension _ArticlesUpdate on _ArticlesScreenState {
  bool get _updating => widget.update && (_record?.published ?? false);

  /// The published version, over the editor: Back returns to the changes.
  void _viewLive() =>
      unawaited(context.push(AppRouter.articlePath(_record!.draft.id)));

  List<Widget> _updateActions({required bool phone}) => [
    if (!phone)
      AppPillButton(
        label: 'View live',
        variant: AppButtonVariant.text,
        compact: true,
        onPressed: _viewLive,
      ),
    AppPillButton(
      key: const ValueKey('article-update'),
      label: 'Update',
      compact: true,
      busy: _publishing,
      busySemanticsLabel: 'Updating',
      // Enabled once something changed; Update then says what is missing.
      onPressed: _publishing || !_dirty ? null : () => unawaited(_update()),
    ),
  ];

  /// Says that the article is live, and what Update does.
  Widget _liveNote({required bool phone}) {
    final day = _record!.publishedAt;
    return AppNote(
      [
        if (!phone && day != null)
          'Published ${formatDayNear(day, DateTime.now())}.',
        'Readers still see the old version until you update.',
      ].join(' '),
      action: phone
          ? AppPillButton(
              label: 'View live',
              variant: AppButtonVariant.text,
              compact: true,
              onPressed: _viewLive,
            )
          : null,
    );
  }

  Future<void> _update() async {
    if (_publishing || !_updating) return;
    final missing = _publishChecklist();
    if (missing.isNotEmpty) {
      await _showPublishChecklist(missing, title: 'Not ready to update');
      return;
    }
    final record = _record!;
    final draft = _draft;
    final generation = _generation;
    setState(() {
      _publishing = true;
      _error = null;
    });
    try {
      final updated = await _repository.update(
        draft,
        expectedRevision: record.draft.revision,
      );
      if (!mounted) return;
      if (generation != _generation) {
        // Typed on while it was sent: the published version has the sent
        // text, and the newer edits wait for the next Update.
        setState(() {
          _record = updated;
          _conflict = null;
        });
        return;
      }
      _debounce?.cancel();
      _localWrite?.cancel();
      await _clearLocal(record.draft.id);
      if (!mounted) return;
      setState(() {
        _record = updated;
        _dirty = false;
        _conflict = null;
      });
      _contentSnapshot = _contentStamp;
      showAppSnack(context, 'Article updated.');
      // Let PopScope see the clean state before leaving.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      // Back to the reader it was opened from, which reloads; opened from a
      // link, the reader takes the editor's place.
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.replace(AppRouter.articlePath(updated.draft.id));
      }
    } on ArticleRevisionConflict {
      // Changed on another device: the "Changed elsewhere" choice, with the
      // edits kept here.
      try {
        final server = await _repository.get(record.draft.id);
        if (mounted) setState(() => _conflict = server);
      } catch (error) {
        if (mounted) setState(() => _error = _message(error));
      }
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  /// Leaving with changes that were not sent: keep editing (the default),
  /// or discard them (the published version stays as it is).
  Future<bool> _confirmDiscardUpdate() async {
    final discard = await showAppAlertConfirm(
      context,
      title: 'Discard changes?',
      message:
          'Your changes haven’t been published. The published article '
          'stays as it is.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (!discard || !mounted) return false;
    _debounce?.cancel();
    _localWrite?.cancel();
    if (_record case final record?) await _clearLocal(record.draft.id);
    if (!mounted) return false;
    setState(() => _dirty = false);
    // Let PopScope see the clean state before the pop.
    await WidgetsBinding.instance.endOfFrame;
    return mounted;
  }
}
