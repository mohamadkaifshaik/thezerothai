import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/posts/data/posts_repository.dart';
import '../../gen/dzeroth/common/v1/common.pb.dart' as common;

/// Media links are signed for a short time, but the posts that carry them are
/// cached for much longer. Everything that loads one goes through here to tell
/// whether it still works and to get a new one.

/// A player is not started on a link with less than this left. Keep it below
/// the least a link can have left when the server hands it out (five minutes),
/// or a new link would be refused as soon as it arrived.
const kMediaLinkMargin = Duration(minutes: 1);

/// A link fetched this recently works, whatever the device clock says. Below
/// the least a link has left when the server hands it out.
const _kTrustedFor = Duration(minutes: 4);

/// A post with no link to give is not asked for again within this time.
const _kNoLinkGap = Duration(minutes: 1);

/// A fetch that failed is not repeated within this time, so scrolling past a
/// clip while offline does not ask on every look.
const _kFailureGap = Duration(seconds: 15);

/// Whether [raw] is a storage link whose signature has run out, or will within
/// [margin]. Other links never expire.
bool mediaLinkExpired(String raw, {Duration margin = Duration.zero}) {
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.host != 'storage.googleapis.com') return false;
  final stamp = uri.queryParameters['X-Goog-Date'];
  if (stamp == null) {
    // Rows cached before storage became private hold unsigned links.
    return uri.pathSegments.length == 3 &&
        uri.pathSegments.first.endsWith('-media') &&
        uri.pathSegments[1] == 'm';
  }
  final issued = DateTime.tryParse(stamp);
  final seconds = int.tryParse(uri.queryParameters['X-Goog-Expires'] ?? '');
  return issued != null &&
      seconds != null &&
      !DateTime.now()
          .add(margin)
          .isBefore(issued.add(Duration(seconds: seconds)));
}

/// Gets a link to use instead of [stale], or null when there is none.
typedef FreshLink = Future<String?> Function(String stale);

class _Fetched {
  _Fetched(this.media) : at = DateTime.now() {
    media.then<void>((_) {}, onError: (Object _) => failed = true);
  }

  final Future<List<common.MediaRef>> media;
  final DateTime at;
  bool failed = false;

  bool within(Duration time) => DateTime.now().difference(at) < time;
}

/// What was fetched, per repository: a clip scrolled back to does not ask for
/// its post again while the link it got still works.
final _fetched = Expando<Map<String, _Fetched>>();

/// A [FreshLink] for media [index] of [postId], read with `GetPost` so the
/// audience is checked again. Null without a post to ask for.
FreshLink? postMediaLink(BuildContext context, String? postId, int index) =>
    _linkTo(context, postId, index, (ref) => ref.url);

/// [postMediaLink] for the media's still (`thumb_url`).
FreshLink? postThumbLink(BuildContext context, String? postId, int index) =>
    _linkTo(context, postId, index, (ref) => ref.thumbUrl);

FreshLink? _linkTo(
  BuildContext context,
  String? postId,
  int index,
  String Function(common.MediaRef ref) pick,
) {
  if (postId == null || postId.isEmpty) return null;
  final repository = context.read<PostsRepository?>();
  if (repository == null) return null;
  return (stale) => _renew(repository, postId, index, pick, stale);
}

/// The media of [postId] with new links: what was fetched a moment ago, else
/// `GetPost`.
Future<List<common.MediaRef>> loadPostMedia(
  PostsRepository repository,
  String postId,
) {
  final known = _fetched[repository]?[postId];
  if (known != null && !known.failed && known.within(_kTrustedFor)) {
    return known.media;
  }
  return _fetch(repository, postId).media;
}

_Fetched _fetch(PostsRepository repository, String postId) {
  final cache = _fetched[repository] ??= {};
  return cache[postId] = _Fetched(
    Future.sync(() => repository.getPost(postId))
        .then((view) => view.post.media),
  );
}

Future<String?> _renew(
  PostsRepository repository,
  String postId,
  int index,
  String Function(common.MediaRef ref) pick,
  String stale,
) async {
  Future<String> read(_Fetched fetched) async {
    final ref = (await fetched.media).elementAtOrNull(index);
    return ref == null ? '' : pick(ref);
  }

  try {
    final known = _fetched[repository]?[postId];
    if (known != null && known.failed) {
      if (known.within(_kFailureGap)) return null;
    } else if (known != null) {
      final url = await read(known);
      final trusted = known.within(_kTrustedFor);
      if (url.isEmpty) {
        if (known.within(_kNoLinkGap)) return null;
      } else if (url == stale) {
        if (trusted) return null;
      } else if (trusted || !mediaLinkExpired(url, margin: kMediaLinkMargin)) {
        return url;
      }
    }
    final url = await read(_fetch(repository, postId));
    return url.isEmpty || url == stale ? null : url;
  } on Object {
    // Offline, rate limited or gone.
    return null;
  }
}

/// One clip's link: the one it came with, or the one fetched in its place.
class ClipLink {
  ClipLink(this.original, this._fetch);

  /// The link the post was cached with.
  final String original;
  final FreshLink? _fetch;
  String? _fresh;
  bool _renewed = false;
  bool _gaveUp = false;

  /// The link to load.
  String get current => _fresh ?? original;

  /// Whether [current] must be replaced before it is loaded.
  bool get expired =>
      _fetch != null && mediaLinkExpired(current, margin: kMediaLinkMargin);

  /// Whether a failure to load may still be answered with a new link: once,
  /// or again when the new one has itself run out since. Never after a fetch
  /// that had nothing to give.
  bool get mayRenew =>
      _fetch != null && !_gaveUp && (!_renewed || mediaLinkExpired(current));

  /// Fetches a link to use instead of [current]. False when there is none.
  Future<bool> renew() async {
    final fetch = _fetch;
    if (fetch == null) return false;
    _renewed = true;
    final url = await fetch(current);
    if (url == null) {
      _gaveUp = true;
      return false;
    }
    _fresh = url;
    return true;
  }

  /// A viewer asked to try again: a failure may fetch once more.
  void allowRetry() {
    _renewed = false;
    _gaveUp = false;
  }
}
