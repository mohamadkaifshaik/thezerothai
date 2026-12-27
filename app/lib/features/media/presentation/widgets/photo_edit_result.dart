import 'package:flutter/foundation.dart';

import '../../domain/photo_edit.dart';

/// What the editor returns on Next (or the alt text's Done).
@immutable
class PhotoEditResult {
  const PhotoEditResult({required this.edit, required this.altText});
  final PhotoEdit edit;
  final String altText;
}
