part of 'post_card.dart';

/// Full Story on a post card (behind the `full_story` flag): readers' context
/// above the actions (or the line that asks to rate it), the book in the action
/// row that adds some, the red pill of a scam warning under the text and the
/// warning before its links, and the nudge before sharing a post whose story
/// is still developing. Where a row has no book (no action row, or a reply) the
/// menu offers to add context.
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

  /// The quoted post's red pill inside the embed of a QUOTE row, or null.
  Widget? _embedScamPill(BuildContext context) {
    final story = _embedStory;
    if (story == null || !storyIsScam(story)) return null;
    if (!_fullStoryOn(context)) return null;
    return _pill(
      context,
      key: const ValueKey('embed-full-story-pill'),
      story: story,
      postId: _post.embedded.postId,
    );
  }

  /// The quoted post's context inside the embed: a quote must not launder the
  /// post it shows. Rating it is asked for on the post itself.
  PostContext? _embedContext(BuildContext context) {
    final story = _embedStory;
    final repo = _storiesRepository(context);
    if (story == null || repo == null || !_fullStoryOn(context)) return null;
    if (!PostContext.shows(story, canRate: false)) return null;
    // The quote is that context itself: [_contextBlock] says so.
    if (_isFullStoryOf(story)) return null;
    return PostContext(
      repository: repo,
      postId: _post.embedded.postId,
      summary: story,
      maxLines: 3,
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

  /// What the book of the action row does: it adds context. Null for none.
  VoidCallback? _storyAction(BuildContext context) {
    // A page of replies stays calm: their menu offers it.
    if (inConversation && !focal) return null;
    return _addContextAction(context);
  }

  /// The red pill under the text: a scam warning's only.
  Widget? _scamPill(BuildContext context) {
    final story = _rowStory;
    if (story == null || !storyIsScam(story) || !_fullStoryOn(context)) {
      return null;
    }
    return _pill(context, story: story, postId: _storyPostId);
  }

  Widget _pill(
    BuildContext context, {
    Key? key,
    required st.StorySummary story,
    required String postId,
  }) => Padding(
    // The pill's own tap slop already adds space above it.
    padding: const EdgeInsets.only(top: AppSpacing.sm - FullStoryPill.hitSlop),
    child: FullStoryPill(
      key: key,
      summary: story,
      onTap: () => _openStory(context, story, postId: postId),
    ),
  );

  /// Whether this quote is the context shown under the post it quotes.
  bool _isFullStoryOf(st.StorySummary? story) =>
      story != null &&
      story.leadNote.answerPostId.isNotEmpty &&
      story.leadNote.answerPostId == _post.postId;

  /// Opens the composer to answer the row's post with a post of one's own;
  /// null where the server would refuse the quote: quotes are off, someone
  /// else's protected post, a members-only post, or a protected viewer.
  StoryAnswerOpener? _answerWithPost(BuildContext context) {
    final own = _isOwnRow;
    if (_post.communityMembersOnly || heldByCommunity(_post)) return null;
    final profile = context.read<OnboardingBloc>().state.profile;
    if (profile?.isPrivate ?? false) return null;
    if (own &&
        _post.visibility == pbenum.Visibility.VISIBILITY_FOLLOWERS &&
        _post.author.userId != profile?.userId) {
      return null;
    }
    try {
      if (!quoteCreationAllowed(context)) return null;
    } on ProviderNotFoundException {
      return null;
    }
    return (reason) {
      if (!context.mounted) return;
      unawaited(
        context.push(
          AppRouter.composeFullStoryPath(
            _storyPostId,
            reason: reason?.name ?? '',
          ),
          extra: quotePreviewOf(view),
        ),
      );
    };
  }

  /// Readers' context above the actions, or the line that asks to rate it;
  /// null for neither. [full] draws the whole note.
  Widget? _contextBlock(BuildContext context, {required bool full}) {
    final story = _rowStory;
    final repo = _storiesRepository(context);
    if (repo == null || !_fullStoryOn(context)) return null;
    final canRate = watchCanRateStories(context, now: now);
    if (story == null || !PostContext.shows(story, canRate: canRate)) {
      return _isFullStoryOf(_embedStory) ? const StoryAnswerMark() : null;
    }
    return PostContext(
      repository: repo,
      postId: _storyPostId,
      summary: story,
      canRate: canRate,
      maxLines: full ? null : 4,
      onAnswer: _answerWithPost(context),
    );
  }

  void _openStory(
    BuildContext context,
    st.StorySummary story, {
    required String postId,
  }) {
    final repo = _storiesRepository(context);
    if (repo == null) return;
    unawaited(
      showFullStorySheet(
        context,
        repository: repo,
        postId: postId,
        summary: story,
      ),
    );
  }

  /// "Add Full Story", in the menu where the action row has no book ([hasRow]);
  /// null when it is not on offer: a scam warning takes none, and nor does a
  /// post still waiting for approval.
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
      onAnswer: _answerWithPost(context),
    );
    if (r == null) return;
    messenger?.showAppSnack('Thanks. Your note is waiting for ratings.');
  }

  /// The nudge before Share or Repost, or null when there is none to give.
  VoidCallback? _beforeShare(BuildContext context) {
    final story = _visibleStory;
    if (story == null || !FullStoryShareGuard.applies(story)) return null;
    if (!_fullStoryOn(context)) return null;
    return () => offerFullStoryBeforeShare(
      context,
      summary: story,
      onRead: () => _openStory(context, story, postId: _storyPostId),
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
