import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;

/// The name of a row that opens a post, spoken before what the post says.
String postRowLabel(pb.PostView view) {
  final author = view.post.author;
  final name = author.displayName.isNotEmpty
      ? author.displayName
      : author.handle.isNotEmpty
      ? '@${author.handle}'
      : null;
  return name == null ? 'Post' : 'Post by $name';
}
