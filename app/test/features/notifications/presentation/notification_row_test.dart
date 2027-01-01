import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/notifications/domain/notification_lines.dart';
import 'package:dzeroth/features/notifications/presentation/notification_subjects.dart';
import 'package:dzeroth/features/notifications/presentation/widgets/notification_row.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as pb;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../support/fixtures/beacons_fixtures.dart';
import '../../../support/fixtures/notifications_fixtures.dart';

void main() {
  final mark = find.byType(DzIcon);

  for (final width in const [360.0, 599.0, 600.0, 1024.0, 1440.0]) {
    testWidgets('at $width: the photo with its mark, then the sentence', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: NotificationRow(
                notification: notif('n1', minutesAgo: 5),
                unread: false,
                now: kNotifBase,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      final row = tester.getRect(find.byType(NotificationRow));
      final photo = tester.getRect(find.byType(AppAvatar));
      expect(photo.topLeft - row.topLeft, const Offset(16, 12));
      expect(photo.size, const Size.square(44));
      // The 24 dp mark hangs 4 dp over the photo's corner.
      expect(
        tester.getCenter(mark),
        photo.bottomRight + const Offset(4 - 12, 4 - 12),
      );
      final sentence = tester.getRect(find.text('Alice followed you'));
      expect(sentence.left, photo.right + 14);
      expect(tester.takeException(), isNull);
    });
  }

  Widget wrap({required bool unread, double textScale = 1}) {
    return MaterialApp(
      theme: appLightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: SizedBox(
            width: 320,
            child: NotificationRow(
              notification: notif('n1', minutesAgo: 5, actorCount: 3),
              unread: unread,
              now: kNotifBase,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('each kind has its mark', (tester) async {
    for (final (type, icon) in [
      (NotificationType.NOTIFICATION_TYPE_LIKE, DzIcons.like),
      (NotificationType.NOTIFICATION_TYPE_REPOST, DzIcons.repost),
      (NotificationType.NOTIFICATION_TYPE_MENTION, DzIcons.at),
      (NotificationType.NOTIFICATION_TYPE_REPLY, DzIcons.reply),
      (NotificationType.NOTIFICATION_TYPE_FOLLOW, DzIcons.personAdd),
      (NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST, DzIcons.plans),
      (NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED, DzIcons.calendar),
      (NotificationType.NOTIFICATION_TYPE_COMMUNITY_OWNER, DzIcons.shield),
      (NotificationType.NOTIFICATION_TYPE_UNSPECIFIED, DzIcons.bell),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appDarkTheme,
          home: Scaffold(
            body: NotificationRow(
              notification: notif('n', type: type, postId: '1'),
              unread: false,
              now: kNotifBase,
              onTap: () {},
            ),
          ),
        ),
      );
      expect(tester.widget<DzIcon>(mark).data, same(icon), reason: '$type');
    }
  });

  testWidgets('what became of a Full Story note names nobody', (tester) async {
    for (final (type, said) in [
      (
        NotificationType.NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST,
        'Readers added context to your post, Free phones!',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED,
        'Your context is live. People found it helpful, so it shows under the '
            'post, Free phones!',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_STORY_NOTE_DECLINED,
        "Your context isn't shown. People didn't find it helpful enough this "
            'time, Free phones!',
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appDarkTheme,
          home: Scaffold(
            body: NotificationRow(
              notification: pb.Notification(id: 'n', type: type, postId: '1'),
              unread: false,
              now: kNotifBase,
              subject: const NotificationSubject.post('Free phones!'),
              onTap: () {},
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(NotificationRow)).label,
        said,
        reason: '$type',
      );
      expect(find.byType(AppAvatar), findsNothing);
      // The book alone: no mark of what someone did.
      expect(tester.widget<DzIcon>(mark).data, same(DzIcons.book));
      expect(tester.takeException(), isNull);
    }
  });

  test('a mark is readable on its fill in both themes (3:1)', () {
    double contrast((Color, Color) tone) {
      final (a, b) = (
        tone.$1.computeLuminance() + 0.05,
        tone.$2.computeLuminance() + 0.05,
      );
      return a > b ? a / b : b / a;
    }

    for (final tone in AppNotificationMark.values) {
      expect(contrast(tone.light), greaterThan(3), reason: '$tone light');
      expect(contrast(tone.dark), greaterThan(3), reason: '$tone dark');
    }
  });

  group('a row about a plan', () {
    final start = kNotifBase.toLocal().add(const Duration(days: 40));
    beacons.BeaconView plan({bool going = true}) =>
        beaconView(startAt: start, title: 'Sunrise walk')
          ..viewer.participantState = going
              ? beacons.ParticipantState.PARTICIPANT_STATE_ACCEPTED
              : beacons.ParticipantState.PARTICIPANT_STATE_UNSPECIFIED;

    Future<String> label(
      WidgetTester tester,
      NotificationType type, {
      String? detail,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationRow(
              notification: notif('p', minutesAgo: 5, type: type),
              unread: false,
              now: kNotifBase,
              subject: NotificationSubject.plan(plan()),
              detail: detail,
              onTap: () {},
            ),
          ),
        ),
      );
      return tester.getSemantics(find.byType(NotificationRow)).label;
    }

    testWidgets('a request names the plan and carries the note', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      expect(
        await label(
          tester,
          NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
          detail: 'Happy to join.',
        ),
        'Alice asked to join Sunrise walk, Happy to join., 5 minutes ago',
      );
      expect(find.text('Happy to join.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a plan that moved says from when to when', (tester) async {
      final handle = tester.ensureSemantics();
      final now = DateTime(2026, 9, 16, 12);
      Future<String> moved(DateTime from, DateTime to) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NotificationRow(
                notification:
                    notif(
                        'p',
                        type: NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED,
                      )
                      ..clearCreatedAt()
                      ..previousStartAt = ts.Timestamp.fromDateTime(
                        from.toUtc(),
                      )
                      ..startAt = ts.Timestamp.fromDateTime(to.toUtc()),
                unread: false,
                now: now,
                subject: NotificationSubject.plan(plan()),
                onTap: () {},
              ),
            ),
          ),
        );
        return tester
            .getSemantics(find.byType(NotificationRow))
            .label
            .replaceAll('\u202F', ' ');
      }

      expect(
        await moved(DateTime(2026, 9, 16, 17), DateTime(2026, 9, 16, 17, 30)),
        'Sunrise walk moved to 5:30 PM today, '
        "It was 5:00 PM. You're going.",
      );
      expect(
        await moved(DateTime(2026, 9, 16, 17), DateTime(2026, 9, 17, 9)),
        'Sunrise walk moved to 9:00 AM tomorrow, '
        "It was today, 5:00 PM. You're going.",
      );
      expect(
        await moved(DateTime(2026, 9, 20, 17), DateTime(2026, 9, 27, 17)),
        'Sunrise walk moved to Sun, Sep 27, 5:00 PM, '
        "It was Sun, Sep 20, 5:00 PM. You're going.",
      );
      handle.dispose();
    });

    testWidgets('a change leads with the plan, when it is now and your part', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final when = planWhenText(start, now: kNotifBase);
      expect(
        await label(tester, NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED),
        "Sunrise walk has changed, $when, you're going, 5 minutes ago",
      );
      // The plan's drawing stands in for a person.
      expect(find.byType(AppScene), findsOneWidget);
      expect(find.byType(AppAvatar), findsNothing);
      expect(
        await label(
          tester,
          NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED,
        ),
        'Sunrise walk was cancelled, $when, 5 minutes ago',
      );
      expect(
        await label(tester, NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED),
        "Alice accepted you into Sunrise walk, $when, you're going, "
        '5 minutes ago',
      );
      expect(find.byType(AppAvatar), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('a plan gone with its host names a role, not a person', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final n = notif(
      'gone',
      type: NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED,
      beaconId: '1234567890123456789',
    )..actor = common.AuthorSnapshot(displayName: 'The host');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationRow(
            notification: n,
            unread: false,
            now: kNotifBase,
            onTap: () {},
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(NotificationRow)).label,
      startsWith('The host cancelled a plan you joined'),
    );
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('a plan update reads "changed a plan you joined"', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationRow(
            notification: notif(
              'u',
              type: NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED,
              beaconId: '1234567890123456789',
            ),
            unread: false,
            now: kNotifBase,
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.text('Alice changed a plan you joined'), findsOneWidget);
    expect(
      isPlanType(NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED),
      isTrue,
    );
    expect(
      notificationTypeWire(NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED),
      'beacon_updated',
    );
  });

  testWidgets('each community type reads as what happened to you, in the '
      'community tile', (tester) async {
    for (final (type, text, wire) in [
      (
        NotificationType.NOTIFICATION_TYPE_COMMUNITY_BANNED,
        'banned you from a community',
        'community_banned',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_COMMUNITY_UNBANNED,
        'lifted your ban from a community',
        'community_unbanned',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED,
        'made you a moderator of a community',
        'community_moderator_added',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED,
        'removed you as a moderator of a community',
        'community_moderator_removed',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_COMMUNITY_REMOVED,
        'removed you from a community',
        'community_removed',
      ),
      (
        NotificationType.NOTIFICATION_TYPE_COMMUNITY_OWNER,
        'made you the owner of a community',
        'community_owner',
      ),
    ]) {
      for (final width in [360.0, 1024.0]) {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NotificationRow(
                notification: notif(
                  'c',
                  type: type,
                  communityId: '1987654321098765432',
                ),
                unread: false,
                now: kNotifBase,
                onTap: () {},
              ),
            ),
          ),
        );
        expect(
          find.textContaining(text, findRichText: true),
          findsOneWidget,
          reason: '$type at $width',
        );
        expect(tester.takeException(), isNull);
      }
      expect(isCommunityType(type), isTrue);
      expect(isPlanType(type), isFalse);
      expect(notificationTypeWire(type), wire);
    }
  });

  testWidgets('an action is its own semantics node and tap, inside the row', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var rowTaps = 0;
    var actionTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationRow(
            notification: notif('n', minutesAgo: 5),
            unread: false,
            now: kNotifBase,
            onTap: () => rowTaps++,
            action: FilledButton(
              onPressed: () => actionTaps++,
              child: const Text('Follow back'),
            ),
          ),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(RegExp('Alice followed you, .* ago')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Follow back'), findsOneWidget);
    // The row's own node says the sentence and the time, nothing else.
    expect(
      tester.getSemantics(find.byType(NotificationRow)).label,
      'Alice followed you, 5 minutes ago',
    );
    // The time ends the sentence's line; the button sits under both.
    final sentence = tester.getRect(find.text('Alice followed you'));
    final button = tester.getRect(find.byType(FilledButton));
    final time = tester.getRect(
      // "5m", or the weekday in a run that starts just after midnight.
      find.text(
        notificationTime(
          kNotifBase.subtract(const Duration(minutes: 5)),
          kNotifBase,
        ),
      ),
    );
    expect(button.top, greaterThanOrEqualTo(sentence.bottom));
    expect(time.left, greaterThanOrEqualTo(sentence.right));
    expect(time.bottom, lessThanOrEqualTo(button.top));

    await tester.tap(find.byType(FilledButton));
    expect((rowTaps, actionTaps), (0, 1));
    await tester.tap(find.text('Alice followed you'));
    expect((rowTaps, actionTaps), (1, 1));
    handle.dispose();
  });

  testWidgets('RTL: the photo leads on the right, its mark at its left', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: NotificationRow(
              notification: notif('n', minutesAgo: 5),
              unread: true,
              now: kNotifBase,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    final photo = tester.getRect(find.byType(AppAvatar));
    final text = tester.getRect(find.text('Alice followed you'));
    expect(photo.left, greaterThan(text.right));
    expect(
      tester.getCenter(mark),
      photo.bottomLeft + const Offset(-4 + 12, 4 - 12),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long name is clamped to $kNotificationTextLines lines', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            child: NotificationRow(
              notification: notif(
                'n',
                displayName: List.filled(40, 'Verylongname').join(' '),
              ),
              unread: false,
              now: kNotifBase,
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    final text = tester.widget<RichText>(
      find.descendant(
        of: find.byType(NotificationRow),
        matching: find.byWidgetPredicate(
          (w) => w is RichText && w.maxLines == kNotificationTextLines,
        ),
      ),
    );
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('an unread row has the tint and a dot', (tester) async {
    await tester.pumpWidget(wrap(unread: true));

    expect(
      find.descendant(
        of: find.byType(NotificationRow),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material &&
              widget.color == AppPalette.notificationUnreadLight,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('notification-unread-dot')),
      findsOneWidget,
    );
  });

  testWidgets('a read row has no dot', (tester) async {
    await tester.pumpWidget(wrap(unread: false));

    expect(find.byKey(const ValueKey('notification-unread-dot')), findsNothing);
  });

  testWidgets('unread is spoken, and the sentence names the others', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(wrap(unread: true));

    expect(
      find.bySemanticsLabel(RegExp(r'Alice and 2 others.*unread')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('no overflow at 2x text on a narrow width', (tester) async {
    await tester.pumpWidget(wrap(unread: true, textScale: 2));

    expect(tester.takeException(), isNull);
  });

  // The tick after the subject actor's name (only the first named actor of a
  // grouped row): person for `subscriptionVerified`, brand for `verified`
  // (brand wins), spoken once in the row's label.
  group('the verified tick', () {
    pb.Notification ticked({
      bool brand = false,
      bool subscriber = false,
      int actorCount = 1,
      String displayName = 'Alice',
    }) {
      final n = notif(
        'n',
        minutesAgo: 5,
        actorCount: actorCount,
        displayName: displayName,
      );
      n.actor
        ..verified = brand
        ..subscriptionVerified = subscriber;
      return n;
    }

    Future<void> pumpRow(
      WidgetTester tester,
      pb.Notification n, {
      double width = 360,
      double textScale = 1,
      VoidCallback? onTap,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 800),
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: NotificationRow(
                  notification: n,
                  unread: false,
                  now: kNotifBase,
                  onTap: onTap ?? () {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    /// The sentence as drawn, the tick as `[tick]`.
    String sentence(WidgetTester tester) {
      final text = tester.widget<RichText>(
        find.descendant(
          of: find.byType(NotificationRow),
          matching: find.byWidgetPredicate(
            (w) => w is RichText && w.maxLines == kNotificationTextLines,
          ),
        ),
      );
      final out = StringBuffer();
      text.text.visitChildren((span) {
        if (span is WidgetSpan) {
          out.write('[tick]');
        } else if (span is TextSpan) {
          out.write(span.text ?? '');
        }
        return true;
      });
      return out.toString();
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
        await pumpRow(tester, ticked(brand: brand, subscriber: subscriber));
        final badges = find.byType(VerifiedBadge);
        expect(badges, kind == null ? findsNothing : findsOneWidget);
        if (kind != null) {
          expect(tester.widget<VerifiedBadge>(badges).kind, kind);
        }
        expect(
          sentence(tester),
          kind == null ? 'Alice followed you' : 'Alice[tick] followed you',
        );
        expect(
          tester.getSemantics(find.byType(NotificationRow)).label,
          kind == null
              ? 'Alice followed you, 5 minutes ago'
              : 'Alice, ${kind.label}, followed you, 5 minutes ago',
        );
        expect(
          find.bySemanticsLabel(RegExp('Verified brand|Plus subscriber')),
          kind == null ? findsNothing : findsOneWidget,
        );
        handle.dispose();
      });
    }

    for (final width in const [360.0, 1024.0]) {
      testWidgets('at $width a grouped row ticks only the first named actor', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpRow(
          tester,
          ticked(subscriber: true, actorCount: 3),
          width: width,
        );
        expect(find.byType(VerifiedBadge), findsOneWidget);
        expect(sentence(tester), 'Alice[tick] and 2 others followed you');
        expect(
          tester.getSemantics(find.byType(NotificationRow)).label,
          'Alice, Plus subscriber, and 2 others followed you, '
          '5 minutes ago',
        );
        handle.dispose();
      });
    }

    for (final textScale in const [1.0, 2.0]) {
      testWidgets('a long name with the tick at 320dp x$textScale: no '
          'overflow, clamped', (tester) async {
        await pumpRow(
          tester,
          ticked(
            brand: true,
            actorCount: 3,
            displayName: List.filled(12, 'Verylongname').join(' '),
          ),
          width: 320,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(VerifiedBadge), findsOneWidget);
      });
    }

    testWidgets('a tap on the tick opens its sheet; elsewhere the row still '
        'opens', (tester) async {
      var taps = 0;
      await pumpRow(tester, ticked(brand: true), onTap: () => taps++);

      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(taps, 0);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsNothing);

      await tester.tap(find.byType(AppAvatar));
      expect(taps, 1);
    });
  });
}
