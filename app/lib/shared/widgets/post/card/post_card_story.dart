part of 'post_card.dart';

/// Full Story on a post card (behind the `full_story` flag): the pill under
/// the text, "Add Missing Context" and, while all of it is still in review,
/// "Rate Full Story context" in the menu, the scam-link warning and
/// the nudge before sharing a post whose story is still developing. A REPOST
/// row shows its original's story (from the embed), read through the
/// original; it offers no "Add Missing Context" (context goes on the
/// original itself).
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

  Widget? _storyPill(BuildContext context) {
    final story = _visibleStory;
    if (story == null || !_fullStoryOn(context)) return null;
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

  /// The menu's "Rate Full Story context", or null when it is not on offer: a
  /// story with nothing published has no pill, and its notes are published by
  /// the people who rate them.
  VoidCallback? _rateContextAction(BuildContext context) {
    final story = _rowStory;
    if (story == null || story.storyId.isEmpty || _visibleStory != null) {
      return null;
    }
    if (!_fullStoryOn(context)) return null;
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

  /// The menu's "Add Missing Context", or null when it is not on offer (a
  /// scam warning takes none).
  VoidCallback? _addContextAction(BuildContext context) {
    if (!_isOwnRow || _post.postId.isEmpty) return null;
    if (_post.hasStory() && storyIsScam(_post.story)) return null;
    if (!_fullStoryOn(context)) return null;
    if (_storiesRepository(context) == null) return null;
    return () => unawaited(_addContext(context));
  }

  Future<void> _addContext(BuildContext context) async {
    final repo = _storiesRepository(context);
    if (repo == null) return;
    final story = _post.hasStory() && _post.story.storyId.isNotEmpty
        ? _post.story
        : null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final r = await showAddContextSheet(
      context,
      repository: repo,
      postId: _post.postId,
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
