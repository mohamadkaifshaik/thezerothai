import 'package:dzeroth/features/messages/presentation/widgets/inbox_chat_row.dart';
import 'package:dzeroth/core/session/user_ids.dart'
    show kUnavailableAccountName;
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/widgets/conversation_row.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/shared/format/relative_time.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/messaging_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

void main() {
  // The moment of the message itself: five minutes later is already the next
  // day in a run that starts just before midnight.
  final now = kMsgBase;
  // The chat-list clock (WhatsApp style): today's messages show the time.
  final shortTime = formatInboxTime(kMsgBase, now);
  final spokenTime = formatInboxTimeSpoken(kMsgBase, now);

  Future<void> pumpRow(
    WidgetTester tester,
    ConversationRow row, {
    Brightness brightness = Brightness.light,
    double textScale = 1,
    double width = 400,
  }) => pumpThemed(
    tester,
    row,
    brightness: brightness,
    textScale: textScale,
    size: Size(width, 800),
  );

  group('conversationSnippet', () {
    test('a peer message is shown as is', () {
      expect(conversationSnippet(conv('a', snippet: 'hi there')), 'hi there');
    });

    test('own messages get the "You: " prefix', () {
      expect(
        conversationSnippet(conv('a', snippet: 'on my way', fromSelf: true)),
        'You: on my way',
      );
    });

    test('tombstones read as text, never the empty snippet', () {
      expect(
        conversationSnippet(
          conv(
            'a',
            snippet: '',
            lastState: MessageState.MESSAGE_STATE_DELETED_ACCOUNT,
          ),
        ),
        kConversationDeletedSnippet,
      );
      expect(
        conversationSnippet(
          conv('a', snippet: '', lastState: MessageState.MESSAGE_STATE_REMOVED),
        ),
        kConversationRemovedSnippet,
      );
    });

    test('no preview yet is empty', () {
      expect(conversationSnippet(conv('a')), '');
    });
  });

  testWidgets('an encrypted row draws the preview, speaks it and keeps one '
      'reader stop', (tester) async {
    await pumpRow(
      tester,
      ConversationRow(
        conversation: conv('a', snippet: '')..lastMessage.encrypted = true,
        now: now,
        preview: const ConversationPreview(
          kind: PreviewKind.text,
          text: 'vault words',
          mine: true,
        ),
      ),
    );

    expect(find.text('You: vault words'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(ConversationRow)).label,
      contains('You: vault words'),
    );
  });

  testWidgets('an encrypted row without a preview reads the placeholder', (
    tester,
  ) async {
    await pumpRow(
      tester,
      ConversationRow(
        conversation: conv('a', snippet: 'server words'),
        now: now,
        knownEncrypted: true,
      ),
    );

    expect(find.text(kEncryptedPlaceholderText), findsOneWidget);
    expect(find.text('server words'), findsNothing);
    expect(
      tester.getSemantics(find.byType(ConversationRow)).label,
      contains(kEncryptedPlaceholderText),
    );
  });

  testWidgets(
    'shows name, relative time and snippet; the handle is spoken only',
    (tester) async {
      await pumpRow(
        tester,
        ConversationRow(
          conversation: conv('a', snippet: 'hello', fromSelf: true),
          now: now,
        ),
      );

      expect(find.text('Peer a'), findsOneWidget);
      expect(find.text('@peera'), findsNothing);
      expect(find.text(shortTime), findsOneWidget);
      expect(find.text('You: hello'), findsOneWidget);
      expect(find.byKey(InboxChatRow.unreadBadgeKey), findsNothing);
      expect(find.byKey(InboxChatRow.mutedMarkerKey), findsNothing);
      final name = tester.widget<Text>(find.text('Peer a'));
      expect(name.style?.fontWeight, FontWeight.w600);
    },
  );

  testWidgets('the row is 68dp high with a 48dp avatar and no divider', (
    tester,
  ) async {
    await pumpRow(
      tester,
      ConversationRow(
        conversation: conv('a', snippet: 'hello'),
        now: now,
      ),
    );

    expect(tester.getSize(find.byType(ConversationRow)).height, 68);
    expect(find.byType(Divider), findsNothing);
    expect(tester.getSize(find.byType(CircleAvatar).first), const Size(48, 48));
  });

  testWidgets(
    'unread: bold name and snippet, the count pill and "2 unread" when spoken',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRow(
        tester,
        ConversationRow(
          conversation: conv('a', snippet: 'hello', unread: 2),
          now: now,
        ),
      );

      final name = tester.widget<Text>(find.text('Peer a'));
      expect(name.style?.fontWeight, FontWeight.w800);
      final snippet = tester.widget<Text>(find.text('hello'));
      expect(snippet.style?.fontWeight, FontWeight.w600);
      expect(find.byKey(InboxChatRow.unreadBadgeKey), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(ConversationRow)),
        matchesSemantics(
          label: 'Peer a, @peera, hello, $spokenTime, 2 unread',
          isButton: false,
          hasTapAction: false,
        ),
      );
      handle.dispose();
    },
  );

  // FU1 review nit (#1133): an empty handle never reads as "@".
  group('a peer with no handle', () {
    for (final (displayName, shown) in [
      ('Deleted account', 'Deleted account'),
      ('', kUnavailableAccountName),
    ]) {
      testWidgets('display name "$displayName": shown and spoken as "$shown", '
          'with no "@"', (tester) async {
        final handle = tester.ensureSemantics();
        final c = conv('a', snippet: 'hello')
          ..peer.handle = ''
          ..peer.displayName = displayName;
        await pumpRow(tester, ConversationRow(conversation: c, now: now));

        expect(find.text(shown), findsOneWidget);
        expect(find.text('@'), findsNothing);
        final label = tester.getSemantics(find.byType(ConversationRow)).label;
        expect(label, '$shown, hello, $spokenTime');
        expect(label, isNot(contains('@')));
        handle.dispose();
      });
    }

    testWidgets('a handle without a display name is the name, once', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final c = conv('a', snippet: 'hello')..peer.displayName = '';
      await pumpRow(tester, ConversationRow(conversation: c, now: now));
      expect(find.text('@peera'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(ConversationRow)).label,
        '@peera, hello, $spokenTime',
      );
      handle.dispose();
    });
  });

  testWidgets('a read row is not bold and says nothing of unread', (
    tester,
  ) async {
    await pumpRow(
      tester,
      ConversationRow(
        conversation: conv('a', snippet: 'hello'),
        now: now,
      ),
    );

    final snippet = tester.widget<Text>(find.text('hello'));
    expect(snippet.style?.fontWeight, FontWeight.w400);
    expect(find.byKey(InboxChatRow.unreadBadgeKey), findsNothing);
  });

  testWidgets('silent: a muted marker, spoken as "muted"', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpRow(
      tester,
      ConversationRow(
        conversation: conv('a', snippet: 'hello', silent: true),
        now: now,
      ),
    );

    expect(find.byKey(InboxChatRow.mutedMarkerKey), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(ConversationRow)).label,
      endsWith(', muted'),
    );
    handle.dispose();
  });

  testWidgets('with onTap the row is a button that calls it', (tester) async {
    var taps = 0;
    final handle = tester.ensureSemantics();
    await pumpRow(
      tester,
      ConversationRow(
        conversation: conv('a', snippet: 'hello'),
        now: now,
        onTap: () => taps++,
      ),
    );

    expect(
      tester.getSemantics(find.byType(ConversationRow)),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await tester.tap(find.byType(ConversationRow));
    expect(taps, 1);
    handle.dispose();
  });

  forEachThemeAndWidth('a long name, handle and snippet never overflow', (
    tester,
    env,
  ) async {
    final long = conv('a', snippet: 'word ' * 60, unread: 1, silent: true);
    long.peer
      ..displayName = 'A very long display name that cannot possibly fit'
      ..handle = 'a_very_long_handle_that_cannot_fit_either';
    await pumpThemed(
      tester,
      ConversationRow(conversation: long, now: now),
      brightness: env.brightness,
      size: env.size,
      textScale: env.textScale,
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ConversationRow)).height,
      greaterThanOrEqualTo(68),
    );
  }, textScales: kMatrixTextScalesLarge);

  // The tick after the peer's name: person for `subscriptionVerified`, brand
  // for `verified` (brand wins), spoken once in the row's label.
  group('the verified tick', () {
    pb.Conversation ticked({bool brand = false, bool subscriber = false}) {
      final c = conv('a', snippet: 'hello');
      c.peer
        ..verified = brand
        ..subscriptionVerified = subscriber;
      return c;
    }

    for (final (brand, subscriber, kind) in const [
      (false, true, VerifiedKind.plus),
      (true, false, VerifiedKind.brand),
      (true, true, VerifiedKind.brand),
      (false, false, null),
    ]) {
      testWidgets('verified=$brand subscriptionVerified=$subscriber shows '
          '${kind?.name ?? 'no tick'}', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpRow(
          tester,
          ConversationRow(
            conversation: ticked(brand: brand, subscriber: subscriber),
            now: now,
          ),
        );
        final badges = find.byType(VerifiedBadge);
        expect(badges, kind == null ? findsNothing : findsOneWidget);
        if (kind != null) {
          expect(tester.widget<VerifiedBadge>(badges).kind, kind);
        }
        expect(
          tester.getSemantics(find.byType(ConversationRow)).label,
          kind == null
              ? 'Peer a, @peera, hello, $spokenTime'
              : 'Peer a, ${kind.label}, @peera, hello, $spokenTime',
        );
        expect(
          find.bySemanticsLabel(RegExp('Verified brand|Plus subscriber')),
          kind == null ? findsNothing : findsOneWidget,
        );
        handle.dispose();
      });
    }

    forEachThemeAndWidth('a long name wraps; the tick and time stay', (
      tester,
      env,
    ) async {
      final long = ticked(subscriber: true);
      long.peer.displayName =
          'A very long display name that cannot possibly fit';
      await pumpThemed(
        tester,
        ConversationRow(conversation: long, now: now),
        brightness: env.brightness,
        size: env.size,
        textScale: env.textScale,
      );
      expect(tester.takeException(), isNull);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      final name = tester.getRect(find.text(long.peer.displayName));
      final time = tester.getRect(find.text(shortTime));
      expect(tick.left, greaterThanOrEqualTo(name.right));
      // At large text the time stands under the name, which keeps its line.
      if (env.textScale > 1.3) {
        expect(time.top, greaterThanOrEqualTo(name.bottom));
      } else {
        expect(tick.right, lessThanOrEqualTo(time.left));
      }
    }, textScales: kMatrixTextScalesLarge);

    testWidgets('the tick keeps the row at 68dp', (tester) async {
      await pumpRow(
        tester,
        ConversationRow(conversation: ticked(brand: true), now: now),
      );
      expect(find.byType(VerifiedBadge), findsOneWidget);
      expect(tester.getSize(find.byType(ConversationRow)).height, 68);
    });

    testWidgets('the tick moves neither the name '
        'nor the time', (tester) async {
      Future<(Rect, Rect, double)> measure(pb.Conversation c) async {
        await pumpRow(
          tester,
          ConversationRow(conversation: c, now: now),
          width: 360,
        );
        return (
          tester.getRect(find.text('Peer a')),
          tester.getRect(find.text(shortTime)),
          tester.getSize(find.byType(ConversationRow)).height,
        );
      }

      final plain = await measure(ticked());
      final withTick = await measure(ticked(subscriber: true));
      expect(find.byType(VerifiedBadge), findsOneWidget);
      expect(withTick, plain);
    });

    testWidgets('a tap on the tick opens its sheet; elsewhere the row still '
        'opens the conversation', (tester) async {
      var taps = 0;
      await pumpRow(
        tester,
        ConversationRow(
          conversation: ticked(brand: true),
          now: now,
          onTap: () => taps++,
        ),
      );

      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(taps, 0);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsNothing);

      await tester.tap(find.text('hello'));
      expect(taps, 1);
    });
  });
}
