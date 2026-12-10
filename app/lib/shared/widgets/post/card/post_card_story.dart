part of 'post_card.dart';

/// Full Story on a post card (behind the `full_story` flag): the pill under
/// the text, "Add Missing Context" in the menu, the scam-link warning and
/// the nudge before sharing a post whose story is still developing. A REPOST
/// row carries none of these (its original's story is not in the feed row).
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

  /// The row's story when it has one the reader may see.
  st.StorySummary? get _visibleStory =>
      _isOwnRow && _post.hasStory() && FullStoryPill.visibleFor(_post.story)
      ? _post.story
      : null;

  Widget? _storyPill(BuildContext context) {
    final story = _visibleStory;
    if (story == null || !_fullStoryOn(context)) return null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: FullStoryPill(
        summary: story,
        onTap: () => _openStory(context, story),
      ),
    );
  }

  void _openStory(BuildContext context, st.StorySummary story) {
    final repo = _storiesRepository(context);
    if (repo == null) return;
    unawaited(
      showFullStorySheet(
        context,
        repository: repo,
        postId: _post.postId,
        summary: story,
      ),
    );
  }

  /// The menu's "Add Missing Context", or null when it is not on offer.
  VoidCallback? _addContextAction(BuildContext context) {
    if (!_isOwnRow || _post.postId.isEmpty) return null;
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
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Thanks. Your note is in Pending Review.'),
        ),
      );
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
    if (!_isOwnRow || !_post.hasStory() || !storyIsScam(_post.story)) {
      return true;
    }
    if (!_fullStoryOnNow(context)) return true;
    if (!(uri.scheme == 'http' || uri.scheme == 'https')) return true;
    return confirmScamLink(
      context,
      repository: _storiesRepository(context),
      summary: _post.story,
      uri: uri,
    );
  }
}
