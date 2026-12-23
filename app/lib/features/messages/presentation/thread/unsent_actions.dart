import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart' show UnsentDiscard;
import '../e2ee/encryption_copy.dart' show unsentDiscardText;

/// "Tap to retry" and "Discard" under the own messages of a thread that are not
/// delivered: one call per message at a time, so a double tap asks once.
class UnsentActions {
  final Set<String> _retrying = {};
  final Set<String> _discarding = {};

  Future<void> retry(String localId, Future<void> Function() run) async {
    if (!_retrying.add(localId)) return;
    try {
      await run();
    } finally {
      _retrying.remove(localId);
    }
  }

  /// Says the line of the answer when it needs one: "may still be delivered" is
  /// never "discarded". The thread itself shows a message that is gone or was
  /// delivered.
  Future<void> discard(
    BuildContext context,
    String localId,
    Future<UnsentDiscard?> Function() run,
  ) async {
    if (!_discarding.add(localId)) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final answer = await run();
      final line = answer == null ? null : unsentDiscardText(answer);
      if (line != null) {
        messenger.showAppSnack(line);
      }
    } finally {
      _discarding.remove(localId);
    }
  }
}
