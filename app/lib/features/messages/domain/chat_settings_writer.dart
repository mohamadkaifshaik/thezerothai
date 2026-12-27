import 'dart:async';

import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'chat_settings.dart';

/// Sends the changes to a chat's settings one at a time, in the order they were
/// made: an Undo tapped before the archive was answered must not arrive first.
/// What shows is always the last answer with the waiting changes on it.
class ChatSettingsWriter {
  final Map<String, _Chat> _chats = {};

  /// Shows [change] on the chat [id] at once and [send]s it after the changes
  /// before it. A refusal takes only this change back and is rethrown.
  /// [before] is the chat's settings now; null (not held here) shows nothing
  /// until the server answers.
  Future<pb.ChatSettings> write({
    required String id,
    required pb.ChatSettings? before,
    required ChatSettingsChange change,
    required FutureOr<void> Function(pb.ChatSettings settings) show,
    required Future<pb.ChatSettings> Function() send,
  }) async {
    final chat = _chats[id] ??= _Chat(before);
    chat.waiting.add(change);
    final turn = chat.last;
    final done = Completer<void>();
    chat.last = done.future;
    Future<void> refresh() async {
      final settings = chat.shown;
      if (settings != null) await show(settings);
    }

    try {
      await refresh();
      await turn;
      final answer = await send();
      chat.confirmed = answer;
      return answer;
    } finally {
      chat.waiting.remove(change);
      if (chat.waiting.isEmpty) _chats.remove(id);
      try {
        await refresh();
      } finally {
        done.complete();
      }
    }
  }
}

class _Chat {
  _Chat(this.confirmed);

  pb.ChatSettings? confirmed;
  final List<ChatSettingsChange> waiting = [];
  Future<void> last = Future.value();

  pb.ChatSettings? get shown {
    final settings = confirmed;
    if (settings == null) return null;
    return waiting.fold<pb.ChatSettings>(
      settings,
      (shown, change) => change.applied(shown),
    );
  }
}
