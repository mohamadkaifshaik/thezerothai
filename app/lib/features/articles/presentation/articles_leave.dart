// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// Leaving the editor safely, the device copy of unsaved edits and block
/// removal with undo, for [_ArticlesScreenState].
extension _ArticlesLeave on _ArticlesScreenState {
  /// How long leaving waits for a save before offering to leave anyway.
  static const _leaveSaveTimeout = Duration(seconds: 10);

  /// Writes the editor's content to this device (unsaved edits only).
  Future<void> _writeLocal() async {
    final record = _record;
    final store = _localDrafts;
    if (_blockedDraft != null ||
        record == null ||
        store == null ||
        !_dirty ||
        (record.published && !_updating) ||
        record.publicationPending) {
      return;
    }
    try {
      await store.write(_draft);
    } on Object {
      // The device copy is a safety net: a storage failure never blocks
      // writing, and the server save carries on.
    }
  }

  Future<void> _clearLocal(String articleId) async {
    if (_blockedDraft != null) return;
    try {
      await _localDrafts?.clear(articleId);
    } on Object {
      // A stale copy is harmless: it is dropped once it matches the server.
    }
  }

  /// Brings back edits kept on this device that the server never got (an
  /// app kill, a closed tab, leaving offline). Edits made on the version the
  /// server still holds are restored and saved; edits made before the
  /// article changed elsewhere are restored behind the "Changed elsewhere"
  /// choice, so neither copy is dropped without the author choosing.
  Future<void> _restoreLocal(ArticleRecord record, int loadGeneration) async {
    final store = _localDrafts;
    if (store == null) return;
    final LocalArticleDraft? local;
    try {
      local = await store.read(record.draft.id);
      if (local != null &&
          (local.draft.authorId != record.draft.authorId ||
              local.draft.id != record.draft.id)) {
        throw const UnreadableArticleDraft();
      }
    } catch (error) {
      if (mounted && loadGeneration == _loadGeneration) {
        setState(
          () => _blockedDraft = error is UnreadableArticleDraft
              ? error
              : const UnreadableArticleDraft(),
        );
      }
      return;
    }
    if (!mounted || loadGeneration != _loadGeneration) return;
    _blockedDraft = null;
    if (local == null) return;
    final mine = local.draft;
    final same =
        _ArticlesScreenState._keyOf(
          mine.title,
          mine.coverMediaId,
          mine.blocks,
        ) ==
        _ArticlesScreenState._keyOf(
          record.draft.title,
          record.draft.coverMediaId,
          record.draft.blocks,
        );
    if (record.published && !widget.update) {
      // Kept for the next time the author edits it.
      return;
    }
    if (same || record.publicationPending) {
      await _clearLocal(record.draft.id);
      return;
    }
    _applyContent(mine.title, mine.coverMediaId, mine.blocks);
    final stale = mine.revision != record.draft.revision;
    setState(() {
      _dirty = true;
      _generation++;
      if (stale) _conflict = record;
    });
    _contentSnapshot = _contentStamp;
    if (!stale && !record.published) {
      _debounce?.cancel();
      _debounce = Timer(
        const Duration(milliseconds: 200),
        () => unawaited(_save()),
      );
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Restored changes that weren’t saved yet.')),
    );
  }

  /// Whether the editor may be left now: its changes are saved, or the
  /// author chose to leave without them (they stay on this device). An empty
  /// draft is deleted on the way out unless [sameArticle] (another view of
  /// this article: Preview, Focus).
  Future<bool> _readyToLeave({bool sameArticle = false}) async {
    final record = _record;
    if (_updating) return !_dirty || await _confirmDiscardUpdate();
    if (record == null ||
        widget.reader ||
        widget.preview ||
        record.published ||
        record.publicationPending) {
      return true;
    }
    var saved = true;
    if (_dirty || _saving) {
      try {
        saved = await _save().timeout(_ArticlesLeave._leaveSaveTimeout);
      } on TimeoutException {
        saved = false;
      }
    }
    if (!mounted) return false;
    if (!saved && !await _confirmLeaveUnsaved()) return false;
    if (!mounted) return false;
    if (!sameArticle) await _discardIfEmpty();
    return mounted;
  }

  /// The save failed or hangs: keep editing (the default), or leave with
  /// the changes kept on this device.
  Future<bool> _confirmLeaveUnsaved() async {
    final kept = _localDrafts != null;
    final leave = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Changes not saved yet'),
        content: Text(
          kept
              ? 'We couldn’t save your latest changes. They’re kept on '
                    'this device and will be saved when you open this draft '
                    'again.'
              : 'We couldn’t save your latest changes. If you leave now, '
                    'they’ll be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(kept ? 'Leave' : 'Discard and leave'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return false;
    _debounce?.cancel();
    if (_localWrite?.isActive ?? false) _localWrite!.cancel();
    await _writeLocal();
    if (!mounted) return false;
    // Lets PopScope pop: the server copy is behind, the device copy is not.
    setState(() => _dirty = false);
    return true;
  }

  /// Whether the editor holds nothing: no title, cover, text or image.
  bool get _isEmptyDraft =>
      _title.text.trim().isEmpty &&
      _coverMediaId == null &&
      _blocks.every(
        (b) =>
            b.kind != ArticleBlockKind.image &&
            b.kind != ArticleBlockKind.unknown &&
            b.controller.text.trim().isEmpty,
      );

  /// Deletes this draft when it is empty, so abandoned "Write" taps do not
  /// pile up against the server's draft cap. Best effort: a failure leaves
  /// an empty draft, as before.
  Future<void> _discardIfEmpty() async {
    final record = _record;
    if (record == null ||
        record.published ||
        record.publicationPending ||
        _conflict != null ||
        !_isEmptyDraft) {
      return;
    }
    _debounce?.cancel();
    _localWrite?.cancel();
    final repository = _repository;
    setState(() => _dirty = false);
    unawaited(_clearLocal(record.draft.id));
    try {
      await repository.delete(record).timeout(const Duration(seconds: 5));
    } on Object {
      // Stays an empty draft; the author can delete it from the library.
    }
  }

  /// Removes block [index] at once and offers Undo, so a mis-tap never costs
  /// a paragraph.
  void _removeBlock(int index) {
    if (index < 0 || index >= _blocks.length) return;
    final removed = _blocks.removeAt(index);
    setState(() {
      _active = math.max(0, math.min(index, _blocks.length - 1));
      _hoveredBlock = null;
    });
    _changed();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      removed.dispose();
      return;
    }
    var restored = false;
    messenger.hideCurrentSnackBar();
    unawaited(
      messenger
          .showSnackBar(
            SnackBar(
              content: Text(
                removed.kind == ArticleBlockKind.image
                    ? 'Image removed'
                    : 'Block removed',
              ),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (!mounted) return;
                  restored = true;
                  setState(() {
                    final at = math.min(index, _blocks.length);
                    _blocks.insert(at, removed);
                    _active = at;
                  });
                  _changed();
                },
              ),
            ),
          )
          .closed
          .then((_) {
            if (!restored) removed.dispose();
          }),
    );
  }
}
