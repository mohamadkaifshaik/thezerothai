part of 'post_card.dart';

/// Full Story on a post card (behind the `full_story` flag): the button in the
/// action row (add, review or read context), the red pill of a scam warning
/// under the text and the warning before its links, and the nudge before
/// sharing a post whose story is still developing. Where a row has no button
/// (no action row, or a reply nobody added context to) the menu offers the same.
/// A REPOST row stands for its original: it shows, reads and adds the
/// original's context.
extension _PostCardStory on PostCard {
  /// Reactive: only from build.
  bool _fullStoryOn(BuildContext context) {
    try {
      return isFeatureEnabled(context, kFeatureFullStory);
    } on ProviderNotFoundException {
      return false;
    }
  }

  /// Non-reactive: for callbacks.
  bool _fullStoryOnNow(BuildContext context) {
    try {
      return featureEnabledSnapshot(context, kFeatureFullStory);
    } on ProviderNotFoundException {
      return false;
    }
  }

  StoriesRepository? _storiesRepository(BuildContext context) {
    try {
      return context.read<StoriesRepository?>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool get _isOwnRow => _post.kind != PostKind.POST_KIND_REPOST;

  /// The post the row's story is read through: the row itself, or a
  /// repost's original.
  String get _storyPostId {
    if (_isOwnRow) return _post.postId;
    if (!_post.hasEmbedded() || _post.embedded.unavailable) return '';
    return _post.embedded.postId;
  }

  /// The story of what the row shows: its own, or a repost's original's.
  st.StorySummary? get _rowStory {
    if (_isOwnRow) return _post.hasStory() ? _post.story : null;
    if (_storyPostId.isEmpty || !_post.embedded.hasStory()) return null;
    return _post.embedded.story;
  }

  /// The row's story when it has one the reader may see.
  st.StorySummary? get _visibleStory {
    final s = _rowStory;
    return s != null && FullStoryPill.visibleFor(s) ? s : null;
  }

  /// The quoted post's story on a QUOTE row (the embed's own, never the
  /// quote's), or null. A quote must not launder a scam warning: the embed
  /// shows the quoted post's pill and guards its links.
  st.StorySummary? get _embedStory {
    if (_post.kind != PostKind.POST_KIND_QUOTE) return null;
    if (!_post.hasEmbedded() || _post.embedded.unavailable) return null;
    if (_post.embedded.postId.isEmpty || !_post.embedded.hasStory()) {
      return null;
    }
    return _post.embedded.story;
  }

  /// The quoted post's pill inside the embed of a QUOTE row, or null.
  Widget? _embedStoryPill(BuildContext context) {
    final story = _embedStory;
    if (story == null || !FullStoryPill.visibleFor(story)) return null;
    if (!_fullStoryOn(context)) return null;
    return Padding(
      // The pill's own tap slop already adds space above it.
      padding: const EdgeInsets.only(
        top: AppSpacing.sm - FullStoryPill.hitSlop,
      ),
      child: FullStoryPill(
        key: const ValueKey('embed-full-story-pill'),
        summary: story,
        onTap: () {
          final repo = _storiesRepository(context);
          if (repo == null) return;
          unawaited(
            showFullStorySheet(
              context,
              repository: repo,
              postId: _post.embedded.postId,
              summary: story,
            ),
          );
        },
      ),
    );
  }

  /// Opens a link of the quoted post: the quoted post's scam warning first.
  Future<void> _openEmbedLink(BuildContext context, Uri uri) async {
    final story = _embedStory;
    if (story != null &&
        storyIsScam(story) &&
        _fullStoryOnNow(context) &&
        (uri.scheme == 'http' || uri.scheme == 'https')) {
      final open = await confirmScamLink(
        context,
        repository: _storiesRepository(context),
        postId: _post.embedded.postId,
        summary: story,
        uri: uri,
      );
      if (!open || !context.mounted) return;
    }
    await _launchLink(context, uri);
  }

  /// The button of the action row, or null for none.
  FullStoryAction? _storyAction(BuildContext context) {
    if (!_fullStoryOn(context) || _storyPostId.isEmpty) return null;
    // The server takes no context on a post still waiting for approval.
    if (heldByCommunity(_post) || _storiesRepository(context) == null) {
      return null;
    }
    final story = _rowStory;
    final state = fullStoryActionState(story, canRate: _canRate(context));
    if (state == null) return null; // the red pill says it
    if (inConversation && !focal && state == FullStoryActionState.none) {
      return null; // a page of replies stays calm: the menu offers it
    }
    return FullStoryAction(
      state: state,
      onPressed: switch (state) {
        FullStoryActionState.none => () => unawaited(_addContext(context)),
        FullStoryActionState.pending => () => _openStory(
          context,
          story!,
          pending: true,
        ),
        FullStoryActionState.approved ||
        FullStoryActionState.disputed => () => _openStory(context, story!),
      },
    );
  }

  /// Whether the viewer's account is old enough for its ratings to count.
  /// Reactive: only from build.
  bool _canRate(BuildContext context) {
    try {
      return context.select((OnboardingBloc bloc) {
        final profile = bloc.state.profile;
        return profile != null &&
            profile.hasCreatedAt() &&
            (now ?? DateTime.now()).difference(profile.createdAt.toDateTime()) >
                kStoryRaterMinAge;
      });
    } on ProviderNotFoundException {
      return false;
    }
  }

  /// The pill under the text: a scam warning's only. Other stories are read
  /// from the action row, or from here when there is none ([hasRow]).
  Widget? _storyPill(BuildContext context, {required bool hasRow}) {
    final story = _visibleStory;
    if (story == null || !_fullStoryOn(context)) return null;
    if (hasRow && _storyAction(context) != null) return null;
    return Padding(
      // The pill's own tap slop already adds space above it.
      padding: const EdgeInsets.only(
        top: AppSpacing.sm - FullStoryPill.hitSlop,
      ),
      child: FullStoryPill(
        summary: story,
        onTap: () => _openStory(context, story),
      ),
    );
  }

  /// The menu's "Rate Full Story context", or null when it is not on offer or
  /// the action row's button already offers it.
  VoidCallback? _rateContextAction(
    BuildContext context, {
    bool hasRow = false,
  }) {
    final story = _rowStory;
    if (story == null || story.pendingNodeCount == 0 || _visibleStory != null) {
      return null;
    }
    if (!_fullStoryOn(context) || !_canRate(context)) return null;
    if (hasRow && _storyAction(context) != null) return null;
    if (_storiesRepository(context) == null) return null;
    return () => _openStory(context, story, pending: true);
  }

  void _openStory(
    BuildContext context,
    st.StorySummary story, {
    bool pending = false,
  }) {
    final repo = _storiesRepository(context);
    if (repo == null) return;
    unawaited(
      showFullStorySheet(
        context,
        repository: repo,
        postId: _storyPostId,
        summary: story,
        pending: pending,
      ),
    );
  }

  /// The menu's "Add Full Story", or null when it is not on offer (a scam
  /// warning takes none) or the action row has the button. The story sheet it
  /// opens for a story with notes has its own way to add one.
  VoidCallback? _addContextAction(BuildContext context, {bool hasRow = false}) {
    if (_storyPostId.isEmpty || heldByCommunity(_post)) return null;
    final story = _rowStory;
    if (story != null && storyIsScam(story)) return null;
    if (!_fullStoryOn(context)) return null;
    if (hasRow && _storyAction(context) != null) return null;
    if (_storiesRepository(context) == null) return null;
    return () => unawaited(_addContext(context));
  }

  Future<void> _addContext(BuildContext context) async {
    final repo = _storiesRepository(context);
    if (repo == null) return;
    final row = _rowStory;
    final story = row != null && row.storyId.isNotEmpty ? row : null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final r = await showQuickFullStorySheet(
      context,
      repository: repo,
      postId: _storyPostId,
      story: story,
    );
    if (r == null) return;
    messenger?.showAppSnack('Thanks. Your note is in Pending Review.');
  }

  /// The nudge before Share or Repost, or null when there is none to give.
  VoidCallback? _beforeShare(BuildContext context) {
    final story = _visibleStory;
    if (story == null || !FullStoryShareGuard.applies(story)) return null;
    if (!_fullStoryOn(context)) return null;
    return () => offerFullStoryBeforeShare(
      context,
      summary: story,
      onRead: () => _openStory(context, story),
    );
  }

  /// False when the user stayed away from an outside link of a post that
  /// carries a scam warning.
  Future<bool> _passScamGuard(BuildContext context, Uri uri) async {
    final story = _rowStory;
    if (story == null || !storyIsScam(story)) return true;
    if (!_fullStoryOnNow(context)) return true;
    if (!(uri.scheme == 'http' || uri.scheme == 'https')) return true;
    return confirmScamLink(
      context,
      repository: _storiesRepository(context),
      postId: _storyPostId,
      summary: story,
      uri: uri,
    );
  }
}
