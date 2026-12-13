import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/conversation/thread_view.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:flutter_test/flutter_test.dart';

final _target = 'ab' * 16;
var _n = 0;

StoredMessage _reaction(
  int at,
  String emoji, {
  bool mine = false,
  bool remove = false,
  String? target,
}) => StoredMessage(
  conversationId: 'cd' * 16,
  messageId: (++_n).toRadixString(16).padLeft(32, '0'),
  createdAtMicros: at,
  mine: mine,
  state: StoredMessageState.visible,
  generation: 1,
  epoch: 1,
  content: MlsEnvelopeBuilder.reaction(
    targetMessageId: target ?? _target,
    emoji: emoji,
    remove: remove,
    reportKey: const [],
  ).writeToBuffer(),
  controlKind: StoredMessageControlKind.reaction,
);

void main() {
  test('one reaction per side, the newest wins, in any row order', () {
    final r = reactionsOfStored([
      _reaction(3, '😂'),
      _reaction(1, '👍'),
      _reaction(2, '👍', mine: true),
    ]);
    final list = r[_target]!;
    expect(
      [for (final s in list) (s.emoji, s.count, s.mine)],
      [('👍', 1, true), ('😂', 1, false)],
    );
  });

  test('the same emoji from both sides counts two, mine marked', () {
    final list = reactionsOfStored([
      _reaction(1, '❤️'),
      _reaction(2, '❤️', mine: true),
    ])[_target]!;
    expect(list.single.count, 2);
    expect(list.single.mine, isTrue);
  });

  test('a remove clears that side only; nothing left drops the target', () {
    final r = reactionsOfStored([
      _reaction(1, '👍', mine: true),
      _reaction(2, '', mine: true, remove: true),
    ]);
    expect(r.containsKey(_target), isFalse);
  });

  test('invalid emoji and non-visible rows are ignored', () {
    final r = reactionsOfStored([_reaction(1, 'lol'), _reaction(2, '')]);
    expect(r, isEmpty);
  });

  test('validReactionEmoji', () {
    for (final ok in ['👍', '❤️', '👍🏽', '👨‍👩‍👧', '#️⃣']) {
      expect(validReactionEmoji(ok), isTrue, reason: ok);
    }
    for (final bad in ['', 'a', '1', ' 👍', '👍👍👍👍👍👍👍👍👍']) {
      expect(validReactionEmoji(bad), isFalse, reason: bad);
    }
  });
}
