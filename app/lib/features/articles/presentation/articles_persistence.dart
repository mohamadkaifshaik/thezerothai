// ignore_for_file: invalid_use_of_protected_member

part of 'articles_screen.dart';

/// Autosave, conflict handling, publish, cover and delete for [_ArticlesScreenState].
extension _ArticlesPersistence on _ArticlesScreenState {
  /// Saves now; while a save is in flight, waits for it and saves again if
  /// edits arrived meanwhile.
  Future<bool> _save() async {
    if (_blockedDraft != null) return false;
    if (_saveInFlight case final inFlight?) {
      await inFlight;
      if (!mounted) return false;
      if (_saving) return false;
    }
    final future = _saveNow();
    _saveInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_saveInFlight, future)) _saveInFlight = null;
    }
  }

  Future<bool> _saveNow() async {
    _debounce?.cancel();
    // A published article is never saved: Update replaces it.
    if (_record?.published ?? false) return !_dirty;
    if (_saving) return false;
    if (!_dirty) return true;
    if (_conflict != null) return false;
    final generation = _generation;
    final loadGeneration = _loadGeneration;
    final draft = _draft;
    final tooLarge = _sizeError(draft.saveErrors);
    if (tooLarge != null) {
      // Refused locally: the server would reject it. The editor keeps the text.
      setState(() => _error = tooLarge);
      return false;
    }
    final sentKey = _contentKey;
    setState(() => _saving = true);
    try {
      final record = await _repository.save(
        draft,
        expectedRevision: draft.revision,
      );
      if (!mounted || loadGeneration != _loadGeneration) return false;
      setState(() {
        _record = record.images.isEmpty && _record != null
            ? record.withImages(_record!.images)
            : record;
        if (_page != null) {
          _page = ArticlePage(
            _page!.articles
                .map((item) => item.draft.id == record.draft.id ? record : item)
                .toList(),
            nextPageToken: _page!.nextPageToken,
          );
        }
        _dirty = generation != _generation;
        _error = null;
      });
      if (_dirty) {
        _debounce = Timer(
          const Duration(milliseconds: 200),
          () => unawaited(_save()),
        );
      } else {
        // The server has exactly what the device kept: drop the copy.
        _localWrite?.cancel();
        unawaited(_clearLocal(record.draft.id));
      }
      return !_dirty;
    } on ArticleRevisionConflict {
      if (!mounted || loadGeneration != _loadGeneration) return false;
      // Awaited inside the try: _saving stays true until the server copy is
      // read, so an edit made meanwhile cannot send the stale revision; the
      // adopt path queues that follow-up save itself.
      return await _reconcile(draft.id, sentKey, generation, loadGeneration);
    } catch (error) {
      if (mounted && loadGeneration == _loadGeneration) {
        setState(() => _error = _message(error));
      }
      return false;
    } finally {
      if (mounted && loadGeneration == _loadGeneration) {
        setState(() => _saving = false);
      }
    }
  }

  /// A save was refused as stale. When the server already holds exactly what
  /// was sent (an earlier save committed but its reply was lost), adopt the
  /// server revision and carry on. Otherwise the article changed elsewhere:
  /// pause autosave and let the author keep theirs or reload; local blocks
  /// are never dropped without that choice.
  Future<bool> _reconcile(
    String id,
    String sentKey,
    int generation,
    int loadGeneration,
  ) async {
    final ArticleRecord server;
    try {
      server = await _repository.get(id);
    } catch (error) {
      if (mounted && loadGeneration == _loadGeneration) {
        setState(() => _error = _message(error));
      }
      return false;
    }
    if (!mounted || loadGeneration != _loadGeneration) return false;
    final serverKey = _ArticlesScreenState._keyOf(
      server.draft.title,
      server.draft.coverMediaId,
      server.draft.blocks,
    );
    if (serverKey == sentKey && !server.published) {
      setState(() {
        _record = server;
        _dirty = generation != _generation;
        _error = null;
      });
      if (_dirty) {
        _debounce = Timer(
          const Duration(milliseconds: 200),
          () => unawaited(_save()),
        );
      } else {
        _localWrite?.cancel();
        unawaited(_clearLocal(server.draft.id));
      }
      return !_dirty;
    }
    setState(() {
      _conflict = server;
      _error = null;
    });
    return false;
  }

  /// Keep mine: overwrite the server copy with the editor's content, based on
  /// the server revision just read.
  Future<void> _keepMine() async {
    final server = _conflict;
    if (server == null) return;
    setState(() {
      _record = server;
      _conflict = null;
      _dirty = true;
    });
    await (_updating ? _update() : _save());
  }

  /// Reload: replace the editor with the server copy (the author chose to).
  /// The conflict (and the dirty state) clear only when the load succeeds;
  /// until then autosave stays paused and the local text stays.
  Future<void> _reloadServer() async {
    _debounce?.cancel();
    _localWrite?.cancel();
    // The author chose the server copy: the device copy must not come back.
    if (_record case final record?) await _clearLocal(record.draft.id);
    if (!mounted) return;
    await _load(restoreLocal: false);
  }

  Future<void> _create() async {
    if (_creating || _createInFlight) return;
    _createInFlight = true;
    try {
      if (_record != null && !await _readyToLeave()) return;
      if (!mounted) return;
      setState(() => _creating = true);
      final record = await _repository.create();
      if (!mounted) return;
      final location = AppRouter.articleEditPath(record.draft.id);
      // From the library: on top of it, so Back returns there. From an open
      // article: in its place (the library beside it stays the same).
      if (widget.articleId == null) {
        await _pushAndRefresh(location);
      } else {
        context.replace(location);
      }
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      _createInFlight = false;
      if (mounted && _creating) setState(() => _creating = false);
    }
  }

  /// Another view of this article (Preview, Edit, Focus) replaces this page;
  /// another article replaces it too when opened from the library beside the
  /// editor. Only a library page pushes, so Back returns to it.
  Future<void> _navigate(String location) async {
    final id = _record?.draft.id;
    final sameArticle =
        id != null && location.startsWith(AppRouter.articleEditPath(id));
    if (!await _readyToLeave(sameArticle: sameArticle) || !mounted) return;
    if (widget.articleId == null) {
      await _pushAndRefresh(location);
    } else {
      context.replace(location);
    }
  }

  /// Opens [location] over the library and reads the list again on return
  /// (the article may have been edited, published or deleted there).
  Future<void> _pushAndRefresh(String location) async {
    await context.push<void>(location);
    if (mounted && widget.articleId == null) {
      unawaited(_refreshTab(_publishedTab));
    }
  }

  Future<void> _back() async {
    final needsSave = _dirty || _saving;
    if (!await _readyToLeave() || !mounted) return;
    // Let PopScope receive the saved state before attempting a stack pop.
    if (needsSave) await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final id = widget.articleId;
    if (id != null && widget.update && !context.canPop()) {
      // Opened from a link: Back from editing is the article.
      context.go(AppRouter.articlePath(id));
    } else if (id != null &&
        (widget.preview || (widget.focus && !widget.reader))) {
      // Preview and focus are views of the editor: Back is the editor.
      context.replace(AppRouter.articleEditPath(id));
    } else if (context.canPop()) {
      context.pop();
    } else if (id != null && !widget.reader) {
      context.go(AppRouter.articlesPath);
    } else {
      context.go('/home');
    }
  }

  Future<void> _publish() async {
    if (_publishing || _publishInFlight) return;
    _publishInFlight = true;
    try {
      final missing = _publishChecklist();
      if (missing.isNotEmpty) {
        await _showPublishChecklist(missing);
        return;
      }
      if (!await _save() || !mounted) return;
      // Free with Plus on sale: offer Plus instead of a dialog the server
      // would refuse. Decided on a fresh status (Plus may have been bought on
      // another device); unknown status falls through and the server decides.
      await refreshSubscriptionNow(context);
      if (!mounted) return;
      if (subscriptionCanUpsell(context)) {
        await showPlusUpsellDialog(context);
        return;
      }
      final record = _record!;
      final options = await showAppMaterialDialog<_PublishOptions>(
        context: context,
        // On the tablet layout a form dialog (D 560): the confirm width (400)
        // cannot hold the reply choices (T2 ruling 4). Elsewhere unchanged.
        maxWidth: AppSize.dialogMax,
        builder: (_) => _PublishDialog(
          draft: _draft,
          cover: _coverBytes != null
              ? Image.memory(_coverBytes!, fit: BoxFit.cover)
              : record.coverUrl.isNotEmpty && _coverMediaId != null
              ? CachedNetworkImage(
                  imageUrl: record.coverUrl,
                  cacheKey: stableMediaCacheKey(record.coverUrl),
                  imageRenderMethodForWeb: kMediaRenderMethodForWeb,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                )
              : null,
          initialCaption: _retryOptions?.caption ?? record.publicationCaption,
          initialPolicy: _publishPolicy(record),
          locked: record.publicationPending || _retryOptions != null,
          canChooseReplyAudience: _repository.canChooseReplyAudience,
          // Focus mode has no library beside it.
          libraryBeside: !widget.focus && !widget.reader,
        ),
      );
      if (options == null || !mounted) return;
      _policyChoice = options.policy;
      setState(() => _publishing = true);
      _retryOptions = options;
      await _submitPublish(record, options);
    } finally {
      _publishInFlight = false;
      if (mounted && _publishing) setState(() => _publishing = false);
    }
  }

  Future<void> _submitPublish(
    ArticleRecord record,
    _PublishOptions options,
  ) async {
    final publishKey = sha256
        .convert(
          utf8.encode(
            '${record.draft.authorId}:${record.draft.id}:${record.draft.revision}:publish',
          ),
        )
        .toString();
    try {
      final published = await _repository.publish(
        _record!,
        idempotencyKey: publishKey,
        caption: options.caption,
        replyAudience: options.policy,
      );
      // The reader takes the editor's place: Back from it goes where the
      // editor came from (the library, the composer).
      if (mounted) context.replace(AppRouter.articlePath(published.draft.id));
    } catch (error) {
      // FEATURE_DISABLED is FAILED_PRECONDITION, which clears the pending
      // key server-side: the next try may choose again (only Everyone now,
      // the gate remembers the answer), even if the refresh below fails. A
      // record still marked pending would re-lock the dialog and resend the
      // refused policy, so it stops being pending here too.
      // SUBSCRIPTION_REQUIRED: a fresh publish is refused before anything is
      // pending, so nothing locks the next try. A retry of a publication
      // already pending stays pending server-side; the refresh below brings
      // that state back.
      final upsell =
          error is SubscriptionRequiredException &&
          mounted &&
          subscriptionCanUpsell(context);
      if (error is SubscriptionRequiredException) _retryOptions = null;
      if (upsell && mounted) unawaited(showPlusUpsellDialog(context));
      if (error is FeatureDisabledException &&
          error.feature == kFeatureReplyAudience) {
        _retryOptions = null;
        if (_record case final current?
            when current.publicationPending &&
                current.draft.id == record.draft.id) {
          _record = current.withPublicationRefused();
        }
      }
      if (mounted && !upsell) setState(() => _error = _message(error));
      try {
        final refreshed = await _repository.get(record.draft.id);
        if (mounted) {
          setState(() {
            _record = refreshed;
            if (!refreshed.publicationPending) _retryOptions = null;
          });
        }
      } catch (_) {
        /* Preserve the original error and publication intent. */
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  /// What the article still needs before it can be published, in words;
  /// empty when it is ready.
  List<String> _publishChecklist() {
    final draft = _draft;
    final errors = draft.publishErrors;
    return [
      if (_coverUploading || _imageUploads.isNotEmpty)
        'Wait for images to finish uploading.',
      if (errors.contains('title'))
        draft.title.trim().isEmpty
            ? 'Add a title.'
            : 'Fix the title: one line of at most '
                  '$articleMaxTitleCodePoints characters.',
      if (errors.contains('body'))
        draft.plainText.trim().isEmpty &&
                !draft.blocks.any((b) => b.kind == ArticleBlockKind.image)
            ? 'Write the article, or add an image.'
            : 'Shorten the article: at most $articleMaxBodyCodePoints '
                  'characters in $articleMaxBlocks blocks.',
      if (errors.contains('bodySize')) ?_sizeError(errors),
      if (errors.contains('cover')) 'Choose the cover image again.',
      if (errors.contains('altText'))
        'Shorten image alt text to $articleMaxImageAltCodePoints characters.',
      if (errors.contains('caption'))
        'Shorten image captions to $articleMaxImageCaptionCodePoints '
            'characters.',
      if (errors.contains('images')) 'Use at most $articleMaxImages images.',
    ];
  }

  Future<void> _showPublishChecklist(
    List<String> missing, {
    String title = 'Not ready to publish',
  }) async {
    final colors = Theme.of(context).colorScheme;
    await showAppMaterialDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          key: const ValueKey('article-publish-checklist'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in missing)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: AppIconSize.sm,
                      color: colors.error,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(item)),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep editing'),
          ),
        ],
      ),
    );
  }

  /// The reply policy a publication goes out with: a locked retry's or a
  /// pending publication's stored one, else the author's choice, else what
  /// the record stores.
  ReplyAudience _publishPolicy(ArticleRecord record) =>
      _retryOptions?.policy ??
      (record.publicationPending
          ? record.publicationReplyAudience
          : _policyChoice ?? record.publicationReplyAudience);

  Future<void> _cover({bool retry = false}) async {
    if (_coverUploading) return;
    final owner = _record!.draft.authorId;
    final articleId = _record!.draft.id;
    final picker = context.read<ImagePickerService>();
    final processor = context.read<ImageProcessor>();
    _coverUploader ??= MediaUploader(
      repository: context.read<MediaRepository>(),
    );
    bool wanted() =>
        mounted &&
        !_coverCancelled &&
        _record?.draft.authorId == owner &&
        _record?.draft.id == articleId;
    try {
      if (!retry || _coverJob == null) {
        final files = await picker.pickImages(limit: 1);
        if (files.isEmpty || !mounted) return;
        final image = await processor.process(files.single, ImagePurpose.post);
        if (!mounted) return;
        _coverJob = UploadJob(id: const Uuid().v4(), image: image);
      }
      setState(() {
        _coverUploading = true;
        _coverCancelled = false;
        _coverProgress = 0;
      });
      final outcomes = await _coverUploader!.upload(
        purpose: MediaPurpose.MEDIA_PURPOSE_POST,
        jobs: [_coverJob!],
        onProgress: (_, progress) {
          if (wanted()) setState(() => _coverProgress = progress);
        },
        stillWanted: wanted,
      );
      if (!wanted()) return;
      final outcome = outcomes.single;
      if (outcome.status != UploadOutcomeStatus.ready) {
        setState(
          () => _error = outcome.status == UploadOutcomeStatus.rejected
              ? 'This image could not be used. Choose another image.'
              : 'Cover upload failed. Use Retry cover upload to try again.',
        );
        return;
      }
      setState(() {
        _coverMediaId = outcome.mediaId;
        _coverBytes = _coverJob!.image.fullBytes;
      });
      _changed();
    } on UploadInterruptedException {
      // Cancelled, or the editor moved on.
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _coverUploading = false);
    }
  }

  /// Stops the cover upload; the cover stays as it was.
  void _cancelCover() {
    setState(() {
      _coverCancelled = true;
      _coverUploading = false;
      _coverJob = null;
    });
  }

  Future<void> _delete(ArticleRecord article) async {
    if (_deleting.contains(article.draft.id)) return;
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          article.published ? 'Delete published article?' : 'Delete draft?',
        ),
        content: Text(
          article.published
              ? 'This removes the article and its post, with the replies, '
                    'likes and reposts on it. This can\u2019t be undone.'
              : 'This draft will be deleted. This can\u2019t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: colors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting.add(article.draft.id));
    try {
      await _repository.delete(article);
      unawaited(_clearLocal(article.draft.id));
      if (mounted) {
        if (widget.articleId == null) {
          await _load();
        } else if (widget.articleId != article.draft.id) {
          // Deleted from the library beside the editor: this page stays.
          await _loadSide();
        } else {
          // Nothing to save any more: leave without the unsaved guard.
          _debounce?.cancel();
          _localWrite?.cancel();
          setState(() => _dirty = false);
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppRouter.articlesPath);
          }
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _deleting.remove(article.draft.id));
    }
  }
}
