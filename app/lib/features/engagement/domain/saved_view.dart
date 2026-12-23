import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;

/// The chips of the Saved screen, in order. The first four are the saved
/// posts, narrowed by kind on the device; Likes and History are lists of
/// their own. The URL names one with `?tab=<name>`; anything else is [all].
enum SavedView {
  all('All', ''),
  posts('Posts', 'posts'),
  plans('Plans', 'plans'),
  articles('Articles', 'articles'),
  likes('Likes', ''),
  history('History', '');

  const SavedView(this.label, this.kind);

  /// The chip's label.
  final String label;

  /// What a list with none of it calls them.
  final String kind;

  static SavedView fromQuery(String? value) => values.firstWhere(
    (view) => view.name == value,
    orElse: () => SavedView.all,
  );

  /// Whether a saved post belongs under this chip.
  bool holds(pb.PostView view) {
    final post = view.post;
    return switch (this) {
      SavedView.posts => !post.hasBeacon() && !post.hasArticle(),
      SavedView.plans => post.hasBeacon(),
      SavedView.articles => post.hasArticle(),
      _ => true,
    };
  }
}

/// Whether [view] has [query] in its words, its author, or the title of the
/// plan, the article or the post it shares. Case does not matter.
bool savedMatches(pb.PostView view, String query) {
  final wanted = query.trim().toLowerCase();
  if (wanted.isEmpty) return true;
  final post = view.post;
  return [
    post.text,
    post.author.displayName,
    '@${post.author.handle}',
    if (post.hasBeacon()) post.beacon.title,
    if (post.hasArticle()) post.article.title,
    if (post.hasEmbedded() && !post.embedded.unavailable) ...[
      post.embedded.text,
      post.embedded.author.displayName,
      '@${post.embedded.author.handle}',
    ],
  ].any((text) => text.toLowerCase().contains(wanted));
}
