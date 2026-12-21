import 'package:uuid/uuid.dart';

/// Scoped to a single submission form. Only compare what goes on the wire.
class ModerationSubmissionIntent {
  (Object?, String, Object?, String)? _previous;
  late String _key;

  String keyFor(
    Uuid uuid, {
    Object? targetType,
    required String targetId,
    Object? reason,
    required String text,
  }) {
    final next = (targetType, targetId, reason, text.trim());
    if (next != _previous) {
      _key = uuid.v4();
      _previous = next;
    }
    return _key;
  }
}
