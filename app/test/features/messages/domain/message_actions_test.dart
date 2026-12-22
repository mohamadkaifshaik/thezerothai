import 'package:dzeroth/features/messages/domain/message_actions.dart';
import 'package:flutter_test/flutter_test.dart';

// The one list of what a message offers (messages plan P1.1b). Where the chats
// differ is pinned here, so that a difference goes only on purpose.

const _reply = MessageAction.reply;
const _copy = MessageAction.copy;
const _edit = MessageAction.edit;
const _select = MessageAction.select;
const _everyone = MessageAction.deleteForEveryone;
const _me = MessageAction.deleteForMe;
const _report = MessageAction.report;

void main() {
  const now = Duration(minutes: 1);
  const plain = MessageChat.plain;
  const encrypted = MessageChat.encrypted;
  const plainGroup = MessageChat.plainGroup;
  const encryptedGroup = MessageChat.encryptedGroup;

  MessageFacts facts(
    MessageChat chat, {
    bool mine = true,
    bool shown = true,
    Duration? age = now,
    bool hasText = true,
    bool known = true,
    bool stored = true,
    bool writable = true,
  }) => MessageFacts(
    chat: chat,
    mine: mine,
    shown: shown,
    age: age,
    hasText: hasText,
    known: known,
    stored: stored,
    writable: writable,
    // As the screens say it: no reply in a plaintext one-to-one chat.
    canEdit: writable,
    canReply: shown && writable && chat != plain,
    canReport: shown && !mine,
  );

  void offers(MessageFacts facts, List<MessageAction> actions) =>
      expect(messageActions(facts), actions, reason: facts.chat.name);

  test('an own message, just sent: the same everywhere but for a reply', () {
    offers(facts(plain), [_copy, _edit, _select, _everyone, _me]);
    for (final chat in [encrypted, plainGroup, encryptedGroup]) {
      offers(facts(chat), [_reply, _copy, _edit, _select, _everyone, _me]);
    }
  });

  test("another person's message", () {
    offers(facts(plain, mine: false), [_copy, _select, _me, _report]);
    for (final chat in [encrypted, plainGroup, encryptedGroup]) {
      offers(facts(chat, mine: false), [_reply, _copy, _select, _me, _report]);
    }
  });

  test('editing ends 15 minutes after it was sent, everywhere', () {
    for (final chat in MessageChat.values) {
      bool edit(Duration? age) =>
          messageActions(facts(chat, age: age)).contains(_edit);
      expect(edit(const Duration(minutes: 14, seconds: 59)), isTrue);
      expect(edit(const Duration(minutes: 15)), isFalse);
      expect(edit(null), isFalse);
      // This device's clock is behind.
      expect(edit(const Duration(minutes: -3)), isTrue);
    }
  });

  test('a chat the person cannot write to', () {
    offers(facts(encrypted, writable: false), [_copy, _select, _me]);
    for (final chat in [plain, plainGroup, encryptedGroup]) {
      offers(facts(chat, writable: false), [_copy, _select, _everyone, _me]);
    }
  });

  test('a deleted message, or one still on its way', () {
    for (final mine in [true, false]) {
      for (final chat in MessageChat.values) {
        offers(facts(chat, mine: mine, shown: false), [_select, _me]);
        offers(facts(chat, mine: mine, shown: false, stored: false), []);
      }
    }
  });

  test('a photo without words has nothing to copy; a message of a newer app '
      'is not edited', () {
    offers(facts(plain, hasText: false), [_edit, _select, _everyone, _me]);
    offers(facts(encrypted, known: false), [
      _reply,
      _copy,
      _select,
      _everyone,
      _me,
    ]);
  });

  test('a reaction: encrypted chats, a message that is there, where the person '
      'can write', () {
    expect(canReactTo(facts(encrypted)), isTrue);
    expect(canReactTo(facts(encryptedGroup, mine: false)), isTrue);
    expect(canReactTo(facts(plain)), isFalse);
    expect(canReactTo(facts(plainGroup)), isFalse);
    for (final chat in [encrypted, encryptedGroup]) {
      expect(canReactTo(facts(chat, shown: false)), isFalse);
      expect(canReactTo(facts(chat, writable: false)), isFalse);
    }
  });
}
