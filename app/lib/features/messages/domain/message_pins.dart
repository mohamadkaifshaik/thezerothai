import 'e2ee/sender/message_content_codec.dart';

/// The wire name of FEATURE_MESSAGE_PIN: pinning messages in encrypted chats.
/// What others pinned shows whatever it says.
const kFeatureMessagePin = 'message_pin';

/// How many pinned messages a chat shows: the ones pinned last.
const kMaxPinsShown = 3;

/// A pinned message as the bar over a thread shows it. Holds text: no
/// `toString`.
class PinnedMessage {
  const PinnedMessage({required this.messageId, required this.line});

  final String messageId;

  /// One line of it.
  final String line;

  @override
  bool operator ==(Object other) =>
      other is PinnedMessage &&
      other.messageId == messageId &&
      other.line == line;

  @override
  int get hashCode => Object.hash(messageId, line);
}

/// A stored change of a pin: when the server had it, its id, its bytes.
typedef PinChange = ({int atMicros, String id, List<int>? content});

/// The messages that are pinned after [changes], in any order, the one pinned
/// last first. The newest change about a message counts, by the server's time
/// and then by id, so every device shows the same.
List<String> pinnedAfter(Iterable<PinChange> changes) {
  final newest = <String, (PinChange, bool)>{};
  for (final c in changes) {
    final content = c.content;
    if (content == null) continue;
    final pin = decodePin(content);
    if (pin == null) continue;
    final before = newest[pin.targetMessageId]?.$1;
    if (before == null || _compare(c, before) > 0) {
      newest[pin.targetMessageId] = (c, pin.pinned);
    }
  }
  final pinned = [
    for (final e in newest.entries)
      if (e.value.$2) (e.key, e.value.$1),
  ]..sort((a, b) => _compare(b.$2, a.$2));
  return [for (final p in pinned) p.$1];
}

int _compare(PinChange a, PinChange b) {
  final byTime = a.atMicros.compareTo(b.atMicros);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}
