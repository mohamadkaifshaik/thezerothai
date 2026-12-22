import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// One-to-one chats and groups look the same because both screens draw the same
// widgets, `presentation/thread/` (messages plan P1.1b). A screen that defines
// its own again fails here: change the shared one.

void main() {
  const lib = 'lib/features/messages';
  final screens = [
    '$lib/groups/presentation/group_thread_screen.dart',
    '$lib/presentation/thread_screen.dart',
    '$lib/presentation/thread_screen_builders.dart',
    '$lib/presentation/thread_screen_widgets.dart',
    '$lib/presentation/thread_message_actions.dart',
  ];
  final own = {
    'its own line, note, button or placeholder': RegExp(
      r'class _\w*(Pill|Day|EncryptionNote|Newest|Jump|Skeleton)\w* ',
    ),
    'its own message menu': RegExp(r'\bshowMenu\b|ReactionQuickBar\('),
    'its own list': RegExp(r'CustomScrollView\(|ListView'),
    'its own scrolling': RegExp(r'\banimateTo\(|\bensureVisible\('),
  };

  for (final path in screens) {
    test(path.split('/').last, () {
      final source = File(path).readAsStringSync();
      for (final e in own.entries) {
        expect(source, isNot(contains(e.value)), reason: e.key);
      }
    });
  }
}
