import 'package:flutter/foundation.dart';

/// The `/compose` route extra that opens a new post with one photo attached
/// (the photo viewer's "Post Photo"). Honoured only for a new root post
/// (never with a quote or a plan) while photos are offered; the photo is
/// added like a restored one, so the photo editor does not open by itself.
@immutable
class ComposePhotoSeed {
  const ComposePhotoSeed(this.bytes);

  /// The image's encoded bytes, as the picker would give them.
  final Uint8List bytes;
}
