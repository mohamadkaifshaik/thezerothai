import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/text_size_cubit.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/communities/domain/communities_feature_flag.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/domain/notification_prefs.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/settings/data/own_privacy_store.dart';
import 'package:dzeroth/features/settings/domain/message_privacy.dart';
import 'package:dzeroth/features/settings/presentation/message_settings_messages.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/widgets/settings_choice_row.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/settings_tablet_rig.dart';

class _MockNotifications extends Mock implements NotificationsRepository {}

class _MockPosts extends Mock implements PostsRepository {}

class _MemoryTextSize implements TextSizeStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

const _allWidths = [
  360.0,
  599.0,
  600.0,
  839.0,
  840.0,
  1024.0,
  1199.0,
  1200.0,
  1440.0,
];

const _prefsFlags = {kFeatureNotifications, kFeatureNotificationPrefs};
const _privacyFlags = {
  kFeatureMessaging,
  kFeatureReadReceipts,
  kFeatureDmPolicy,
};

/// What the first row of that title says is set now.
String? _valueOf(WidgetTester tester, String title) =>
    (tester.widget<SettingsRow>(_row(title).first).value as Text?)?.data;

const _server = NotificationPushPrefs(
  plans: true,
  mentionsReplies: true,
  likesReposts: false,
  followers: true,
  messages: true,
);

OwnPrivacyStore _store({
  bool receipts = false,
  identity.DmPolicy policy = identity.DmPolicy.DM_POLICY_UNSPECIFIED,
}) => OwnPrivacyStore()
  ..record(
    identity.Profile(
      userId: 'u-alice',
      readReceipts: receipts,
      dmPolicy: policy,
    ),
  );

List<String> _titles(WidgetTester tester) => [
  for (final row in tester.widgetList(
    find.byWidgetPredicate((w) => w is SettingsRow || w is SettingsChoiceRow),
  ))
    row is SettingsRow ? row.title : (row as SettingsChoiceRow).title,
];

Finder _row(String title) => find.byWidgetPredicate(
  (w) =>
      (w is SettingsRow && w.title == title) ||
      (w is SettingsChoiceRow && w.title == title),
);

/// A category: a row of the home, or of the list beside an open page.
Finder _category(String title) => find.byWidgetPredicate(
  (w) =>
      (w is SettingsRow && w.title == title) ||
      (w is SettingsPaneRow && w.title == title),
);

String? _summaryOf(Widget row) => switch (row) {
  SettingsRow(:final subtitle) => subtitle,
  SettingsPaneRow(:final subtitle) => subtitle,
  _ => throw StateError('$row'),
};

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late _MockNotifications notifications;
  late _MockPosts postsRepo;

  setUpAll(() {
    registerFallbackValue(_server);
    registerFallbackValue(const OnboardingRefreshRequested());
  });

  setUp(() {
    notifications = _MockNotifications();
    when(() => notifications.getPushPrefs()).thenAnswer((_) async => _server);
    postsRepo = _MockPosts();
  });

  void stubUpdate(
    SettingsTabletRig rig,
    Future<identity.Profile> Function(Invocation) answer,
  ) {
    when(
      () => rig.identityRepository.updateProfile(
        idempotencyKey: any(named: 'idempotencyKey'),
        readReceipts: any(named: 'readReceipts'),
        dmPolicy: any(named: 'dmPolicy'),
      ),
    ).thenAnswer(answer);
  }

  group('F6 Notifications (notifications + notification_prefs)', () {
    for (final width in _allWidths) {
      for (final (label, extra, shown) in [
        ('both flags', _prefsFlags, true),
        ('notifications only', {kFeatureNotifications}, false),
        ('notification_prefs only', {kFeatureNotificationPrefs}, false),
      ]) {
        testWidgets('$label at ${width.toInt()}', (tester) async {
          final rig = SettingsTabletRig();
          await rig.pump(
            tester,
            width: width,
            height: 2000,
            flags: {...kSettingsTabletFlags, ...extra},
            notifications: notifications,
          );
          final entry = _category('Notifications');
          expect(entry, shown ? findsOneWidget : findsNothing);
          if (shown) {
            expect(
              _summaryOf(tester.widget(entry)),
              'Push, previews, quiet hours',
            );
          }
          // Opening Settings sends nothing; the page loads its own.
          verifyNever(() => notifications.getPushPrefs());
        });
      }
    }

    testWidgets('phone: the row opens the page with the server values', (
      tester,
    ) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        height: 2000,
        flags: {
          ...kSettingsTabletFlags,
          ..._prefsFlags,
          kFeatureMessaging,
          kFeatureBeacons,
        },
        notifications: notifications,
      );
      await _tap(tester, _category('Notifications'));
      expect(rig.uri.toString(), '/settings?c=notifications');
      final switches = {
        for (final row in tester.widgetList<SettingsRow>(
          find.byType(SettingsRow),
        ))
          row.title: row.toggled,
      };
      expect(switches, {
        // The schedule (P1-9): each opens a sheet.
        'Pause all': null,
        'Quiet hours': null,
        'Plans': true,
        'Mentions and replies': true,
        'Likes and reposts': false,
        'Followers': true,
        'Messages': true,
      });
      verify(() => notifications.getPushPrefs()).called(1);
    });

    for (final width in [600.0, 839.0, 840.0, 1024.0, 1199.0]) {
      testWidgets(
        'tablet ${width.toInt()}: the category page is the switches',
        (tester) async {
          final rig = SettingsTabletRig();
          await rig.pump(
            tester,
            width: width,
            height: 1400,
            flags: {...kSettingsTabletFlags, ..._prefsFlags},
            notifications: notifications,
          );
          final category = _category('Notifications');
          await _tap(tester, category);
          expect(rig.uri.toString(), '/settings?c=notifications');
          // Plans needs beacons, Messages needs messaging: hidden here.
          // The schedule rows come first.
          expect(
            [
              for (final row in tester.widgetList<SettingsRow>(
                find.descendant(
                  of: find.byType(SettingsScreen),
                  matching: find.byType(SettingsRow),
                ),
              ))
                row.title,
            ],
            [
              'Pause all',
              'Quiet hours',
              'Mentions and replies',
              'Likes and reposts',
              'Followers',
            ],
          );
        },
      );
    }

    testWidgets('loading shows a placeholder of the same shape, no switch', (
      tester,
    ) async {
      final pending = Completer<NotificationPushPrefs>();
      when(() => notifications.getPushPrefs())
          .thenAnswer((_) => pending.future);
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: AppRouter.notificationSettingsPath,
        flags: {...kSettingsTabletFlags, ..._prefsFlags},
        notifications: notifications,
      );
      expect(
        find.bySemanticsLabel('Loading notification settings'),
        findsOneWidget,
      );
      expect(find.byType(SettingsSwitch), findsNothing);
      pending.complete(_server);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSwitch), findsNWidgets(3));
    });

    testWidgets('a load failure shows the error and Retry loads again', (
      tester,
    ) async {
      var calls = 0;
      when(() => notifications.getPushPrefs()).thenAnswer((_) async {
        if (calls++ == 0) throw const NetworkException('offline');
        return _server;
      });
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: AppRouter.notificationSettingsPath,
        flags: {...kSettingsTabletFlags, ..._prefsFlags},
        notifications: notifications,
      );
      expect(find.byType(SettingsSwitch), findsNothing);
      await _tap(tester, find.text('Retry'));
      expect(find.byType(SettingsSwitch), findsNWidgets(3));
    });

    testWidgets('a switch shows the server value while saving and after a '
        'failure', (tester) async {
      final pending = Completer<NotificationPushPrefs>();
      when(
        () => notifications.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      ).thenAnswer((_) => pending.future);
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: AppRouter.notificationSettingsPath,
        flags: {...kSettingsTabletFlags, ..._prefsFlags},
        notifications: notifications,
      );
      SettingsRow followers() => tester.widget<SettingsRow>(_row('Followers'));
      await tester.tap(_row('Followers'));
      await tester.pump();
      // Still the server's ON, and every switch waits.
      expect(followers().toggled, isTrue);
      expect(followers().onTap, isNull);
      expect(
        tester.widget<SettingsRow>(_row('Mentions and replies')).onTap,
        isNull,
      );

      pending.completeError(const NetworkException('offline'));
      await tester.pumpAndSettle();
      expect(followers().toggled, isTrue);
      expect(followers().onTap, isNotNull);
      expect(find.textContaining('No connection'), findsOneWidget);
      final sent =
          verify(
                () => notifications.updatePushPrefs(
                  idempotencyKey: any(named: 'idempotencyKey'),
                  prefs: captureAny(named: 'prefs'),
                ),
              ).captured.single
              as NotificationPushPrefs;
      // Every group sent, from the server's values, one changed.
      expect(sent, _server.withGroup(NotificationPrefsGroup.followers, false));
    });

    group('P1-9 schedule', () {
      void echo() =>
          when(
            () => notifications.updatePushPrefs(
              idempotencyKey: any(named: 'idempotencyKey'),
              prefs: any(named: 'prefs'),
            ),
          ).thenAnswer(
            (i) async => i.namedArguments[#prefs] as NotificationPushPrefs,
          );

      NotificationPushPrefs sent() =>
          verify(
                () => notifications.updatePushPrefs(
                  idempotencyKey: any(named: 'idempotencyKey'),
                  prefs: captureAny(named: 'prefs'),
                ),
              ).captured.single
              as NotificationPushPrefs;

      Future<void> open(WidgetTester tester, double width) =>
          SettingsTabletRig().pump(
            tester,
            width: width,
            location: AppRouter.notificationSettingsPath,
            flags: {...kSettingsTabletFlags, ..._prefsFlags},
            notifications: notifications,
          );

      for (final width in [360.0, 1024.0]) {
        testWidgets('${width.toInt()}: quiet hours open a sheet; on is 22:00 '
            'to 07:00 in the device offset, with start and end rows', (
          tester,
        ) async {
          echo();
          await open(tester, width);
          expect(_valueOf(tester, 'Quiet hours'), 'Off');
          await _tap(tester, _row('Quiet hours'));
          expect(_row('Starts'), findsNothing);
          await _tap(tester, _row('Quiet hours').last);
          final quiet = sent().quietHours!;
          expect(quiet.startMinute, 22 * 60);
          expect(quiet.endMinute, 7 * 60);
          expect(
            quiet.timeZone,
            fixedOffsetZone(DateTime.now().timeZoneOffset),
          );
          expect(
            tester.widget<SettingsRow>(_row('Quiet hours').last).toggled,
            true,
          );
          expect(_valueOf(tester, 'Starts'), '10 PM');
          expect(_valueOf(tester, 'Ends'), '7 AM');
          // The row behind says it too.
          expect(find.text('10 PM to 7 AM'), findsOneWidget);

          // Off again: the rows go, an explicit "off" is saved.
          await _tap(tester, _row('Quiet hours').last);
          expect(sent().quietHours, isNull);
          expect(_row('Starts'), findsNothing);
          expect(find.text('10 PM to 7 AM'), findsNothing);
        });

        testWidgets('${width.toInt()}: Pause opens the lengths, one pauses, '
            'Resume clears it', (tester) async {
          echo();
          await open(tester, width);
          expect(_valueOf(tester, 'Pause all'), 'Off');
          final before = DateTime.now();
          await _tap(tester, _row('Pause all'));
          expect(find.text('For 1 hour'), findsOneWidget);
          expect(find.text('For 1 week'), findsOneWidget);
          expect(find.text('Resume now'), findsNothing);
          await _tap(tester, find.text('For 8 hours'));
          final until = sent().pausedUntil!;
          expect(
            until.difference(before).inMinutes,
            inInclusiveRange(8 * 60 - 1, 8 * 60 + 1),
          );
          expect(_valueOf(tester, 'Pause all'), startsWith('Until '));

          await _tap(tester, _row('Pause all'));
          await _tap(tester, find.text('Resume now'));
          expect(sent().pausedUntil, isNull);
          expect(_valueOf(tester, 'Pause all'), 'Off');
        });
      }

      testWidgets('with communities on, Communities is a switch', (
        tester,
      ) async {
        echo();
        await SettingsTabletRig().pump(
          tester,
          width: 360,
          location: AppRouter.notificationSettingsPath,
          flags: {...kSettingsTabletFlags, ..._prefsFlags, kFeatureCommunities},
          notifications: notifications,
        );
        expect(tester.widget<SettingsRow>(_row('Communities')).toggled, true);
        await _tap(tester, _row('Communities'));
        expect(sent().communities, isFalse);
      });
    });

    testWidgets('typed without notification_prefs: "not available", nothing '
        'sent (the app router also sends it to Settings)', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: AppRouter.notificationSettingsPath,
        flags: {...kSettingsTabletFlags, kFeatureNotifications},
        notifications: notifications,
      );
      expect(
        find.text("Notification settings aren't available"),
        findsOneWidget,
      );
      verifyNever(() => notifications.getPushPrefs());
    });

    testWidgets('FEATURE_DISABLED on load is "not available" and refreshes the '
        'flags', (tester) async {
      when(() => notifications.getPushPrefs())
          .thenThrow(const FeatureDisabledException('off'));
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: AppRouter.notificationSettingsPath,
        flags: {...kSettingsTabletFlags, ..._prefsFlags},
        notifications: notifications,
      );
      expect(
        find.text("Notification settings aren't available"),
        findsOneWidget,
      );
      verify(() => rig.onboarding.add(const OnboardingRefreshRequested()))
          .called(1);
    });
  });

  group('F3 read receipts and F9 who can message', () {
    for (final width in _allWidths) {
      testWidgets('flags on, server values known: both rows at '
          '${width.toInt()}', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 2000,
          location: '/settings?c=privacy',
          flags: {...kSettingsTabletFlags, ..._privacyFlags},
          ownPrivacy: _store(
            policy: identity.DmPolicy.DM_POLICY_FOLLOWING_ONLY,
          ),
        );
        final titles = _titles(tester);
        final i = titles.indexOf(kMessageSettingsTitle);
        expect(i, greaterThan(titles.indexOf('Blocked and muted accounts')));
        expect(titles[i + 1], kReadReceiptsTitle);
        expect(
          find.descendant(
            of: _row(kMessageSettingsTitle),
            matching: find.text('People you follow'),
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<SettingsRow>(_row(kReadReceiptsTitle)).toggled,
          isFalse,
        );
      });
    }

    for (final (label, flags, store, receipts, who) in [
      ('no server value yet', _privacyFlags, null, false, false),
      ('flags off, defaults', {kFeatureMessaging}, _store(), false, false),
      (
        'flags off, receipts on (undo rule)',
        {kFeatureMessaging},
        _store(receipts: true),
        true,
        false,
      ),
      (
        'flags off, People you follow (undo rule)',
        <String>{},
        _store(policy: identity.DmPolicy.DM_POLICY_FOLLOWING_ONLY),
        false,
        true,
      ),
      (
        'flags on, messaging off',
        {kFeatureReadReceipts, kFeatureDmPolicy},
        _store(),
        false,
        false,
      ),
      (
        'read_receipts only',
        {kFeatureMessaging, kFeatureReadReceipts},
        _store(),
        true,
        false,
      ),
      (
        'dm_policy only',
        {kFeatureMessaging, kFeatureDmPolicy},
        _store(),
        false,
        true,
      ),
    ]) {
      testWidgets(label, (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: 360,
          height: 2000,
          location: '/settings?c=privacy',
          flags: {...kSettingsTabletFlags, ...flags},
          ownPrivacy: store ?? OwnPrivacyStore(),
        );
        expect(
          _row(kReadReceiptsTitle),
          receipts ? findsOneWidget : findsNothing,
        );
        expect(
          _row(kMessageSettingsTitle),
          who ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('read receipts: never shown on before the server says so', (
      tester,
    ) async {
      final pending = Completer<identity.Profile>();
      final rig = SettingsTabletRig();
      stubUpdate(rig, (_) => pending.future);
      final store = _store();
      await rig.pump(
        tester,
        width: 360,
        height: 2000,
        location: '/settings?c=privacy',
        flags: {...kSettingsTabletFlags, ..._privacyFlags},
        ownPrivacy: store,
      );
      SettingsRow row() => tester.widget<SettingsRow>(_row(kReadReceiptsTitle));
      await tester.ensureVisible(_row(kReadReceiptsTitle));
      await tester.pumpAndSettle();
      await tester.tap(_row(kReadReceiptsTitle));
      await tester.pump();
      expect(row().toggled, isFalse);
      expect(row().onTap, isNull, reason: 'disabled while saving');

      pending.complete(identity.Profile(userId: 'u-alice', readReceipts: true));
      await tester.pumpAndSettle();
      expect(row().toggled, isTrue);
      expect(store.value?.readReceipts, isTrue);
      verify(
        () => rig.identityRepository.updateProfile(
          idempotencyKey: any(named: 'idempotencyKey'),
          readReceipts: true,
        ),
      ).called(1);
      verify(
        () => rig.onboarding.add(any(that: isA<OnboardingProfileUpdated>())),
      ).called(1);
    });

    testWidgets('read receipts: a failure reverts to the server value with '
        'a snackbar', (tester) async {
      final rig = SettingsTabletRig();
      stubUpdate(rig, (_) async => throw const NetworkException('offline'));
      await rig.pump(
        tester,
        width: 360,
        height: 2000,
        location: '/settings?c=privacy',
        flags: {...kSettingsTabletFlags, ..._privacyFlags},
        ownPrivacy: _store(receipts: true),
      );
      await _tap(tester, _row(kReadReceiptsTitle));
      expect(
        tester.widget<SettingsRow>(_row(kReadReceiptsTitle)).toggled,
        isTrue,
      );
      expect(find.textContaining('No connection'), findsOneWidget);
    });

    testWidgets('read receipts: FEATURE_DISABLED hides the switch and '
        'refreshes the flags', (tester) async {
      final rig = SettingsTabletRig();
      stubUpdate(
        rig,
        (_) async => throw const FeatureDisabledException(
          'off',
          feature: kFeatureReadReceipts,
        ),
      );
      await rig.pump(
        tester,
        width: 360,
        height: 2000,
        location: '/settings?c=privacy',
        flags: {...kSettingsTabletFlags, ..._privacyFlags},
        ownPrivacy: _store(),
      );
      await _tap(tester, _row(kReadReceiptsTitle));
      expect(_row(kReadReceiptsTitle), findsNothing);
      expect(
        find.text("This setting isn't available right now."),
        findsOneWidget,
      );
      verify(() => rig.onboarding.add(const OnboardingRefreshRequested()))
          .called(1);
    });

    testWidgets('Message settings: People you follow is saved, Everyone '
        'stays selected until the server answers', (tester) async {
      final pending = Completer<identity.Profile>();
      final rig = SettingsTabletRig();
      stubUpdate(rig, (_) => pending.future);
      await rig.pump(
        tester,
        width: 360,
        height: 2000,
        location: '/settings?c=privacy',
        flags: {...kSettingsTabletFlags, ..._privacyFlags},
        ownPrivacy: _store(),
      );
      await _tap(tester, _row(kMessageSettingsTitle));
      expect(rig.uri.path, AppRouter.messageSettingsPath);
      SettingsRow choice(String label) =>
          tester.widget<SettingsRow>(_row(label));
      expect(choice('Everyone').chosen, isTrue);
      expect(_row(kReadReceiptsTitle), findsOneWidget);

      await tester.tap(_row('People you follow'));
      await tester.pump();
      expect(choice('Everyone').chosen, isTrue);
      expect(choice('People you follow').chosen, isFalse);
      expect(choice('Everyone').onTap, isNull);

      pending.complete(
        identity.Profile(
          userId: 'u-alice',
          dmPolicy: identity.DmPolicy.DM_POLICY_FOLLOWING_ONLY,
        ),
      );
      await tester.pumpAndSettle();
      expect(choice('People you follow').chosen, isTrue);
      verify(
        () => rig.identityRepository.updateProfile(
          idempotencyKey: any(named: 'idempotencyKey'),
          dmPolicy: identity.DmPolicy.DM_POLICY_FOLLOWING_ONLY,
        ),
      ).called(1);
    });

    testWidgets('Message settings with dm_policy off offers only the way '
        'back to Everyone', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: AppRouter.messageSettingsPath,
        flags: {...kSettingsTabletFlags, kFeatureMessaging},
        ownPrivacy: _store(policy: identity.DmPolicy.DM_POLICY_FOLLOWING_ONLY),
      );
      expect(find.byType(SettingsRing), findsNWidgets(2));
      expect(_row(kReadReceiptsTitle), findsNothing);

      final rig2 = SettingsTabletRig();
      await rig2.pump(
        tester,
        width: 360,
        location: AppRouter.messageSettingsPath,
        flags: {...kSettingsTabletFlags, kFeatureMessaging},
        ownPrivacy: _store(),
      );
      expect(find.byType(SettingsRing), findsNothing);
      expect(find.text(kMessageSettingsUnavailableTitle), findsOneWidget);
    });

    testWidgets(
      'tablet band B: Message settings is a Privacy and safety leaf',
      (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: 1024,
          location: '/settings?c=privacy',
          flags: {...kSettingsTabletFlags, ..._privacyFlags},
          ownPrivacy: _store(),
        );
        await _tap(tester, inSettingsPage(_row(kMessageSettingsTitle)));
        expect(rig.uri.path, AppRouter.messageSettingsPath);
        expect(selectedInCategoriesPane(tester), 'Privacy and safety');
      },
    );
  });

  group('F7 text size', () {
    for (final width in _allWidths) {
      testWidgets('next to Appearance at ${width.toInt()}, applies at once', (
        tester,
      ) async {
        final store = _MemoryTextSize();
        final cubit = TextSizeCubit(store);
        addTearDown(cubit.close);
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 2400,
          location: '/settings?c=display',
          textSize: cubit,
        );
        final titles = _titles(tester);
        expect(titles.indexOf('Text size'), titles.indexOf('Appearance') + 1);
        await _tap(tester, find.widgetWithText(AppFilterPill, '130%'));
        expect(cubit.state, AppTextSize.larger);
        expect(store.value, 'larger');
        final scaler = MediaQuery.textScalerOf(
          tester.element(find.text('Text size').first),
        );
        expect(scaler.scale(10), closeTo(13, 1e-9));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the display summary names text size', (tester) async {
      final cubit = TextSizeCubit(_MemoryTextSize());
      addTearDown(cubit.close);
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 1024, textSize: cubit);
      expect(
        _summaryOf(
          tester.widget(inCategoriesPane(_category('Display and data'))),
        ),
        'Theme, text size',
      );
    });
  });

  group('F33 posts waiting', () {
    posts.ScheduledPost item(posts.ScheduledPostStatus status) =>
        posts.ScheduledPost(status: status);

    for (final (label, items, next, subtitle) in [
      (
        'pending only, not failed',
        [
          item(posts.ScheduledPostStatus.SCHEDULED_POST_STATUS_PENDING),
          item(posts.ScheduledPostStatus.SCHEDULED_POST_STATUS_FAILED),
          item(posts.ScheduledPostStatus.SCHEDULED_POST_STATUS_PENDING),
        ],
        '',
        '2 posts waiting',
      ),
      (
        'one',
        [item(posts.ScheduledPostStatus.SCHEDULED_POST_STATUS_PENDING)],
        '',
        '1 post waiting',
      ),
      (
        'more pages: a lower bound',
        [item(posts.ScheduledPostStatus.SCHEDULED_POST_STATUS_PENDING)],
        'next',
        '1+ posts waiting',
      ),
      ('none: nothing drawn', <posts.ScheduledPost>[], '', null),
    ]) {
      testWidgets(label, (tester) async {
        when(
          () => postsRepo.listScheduledPosts(
            pageSize: any(named: 'pageSize'),
            pageToken: any(named: 'pageToken'),
          ),
        ).thenAnswer(
          (_) async => posts.ListScheduledPostsResponse(
            scheduledPosts: items,
            nextPageToken: next,
          ),
        );
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: 360,
          location: '/settings?c=account',
          posts: postsRepo,
        );
        expect(
          tester.widget<SettingsRow>(_row('Scheduled posts')).subtitle,
          subtitle,
        );
        verify(() => postsRepo.listScheduledPosts(pageSize: 20)).called(1);
      });
    }

    testWidgets('a failure draws no subtitle and no message', (tester) async {
      when(
        () => postsRepo.listScheduledPosts(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenThrow(const NetworkException('offline'));
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 1024,
        location: '/settings?c=account',
        posts: postsRepo,
      );
      expect(
        tester.widget<SettingsRow>(_row('Scheduled posts')).subtitle,
        isNull,
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('band B: the list beside the page adds no call', (
      tester,
    ) async {
      when(
        () => postsRepo.listScheduledPosts(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => posts.ListScheduledPostsResponse());
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 1024,
        location: '/settings?c=account',
        posts: postsRepo,
      );
      verify(
        () => postsRepo.listScheduledPosts(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).called(1);
    });
  });

  group('every R4 row on: no overflow, 48 dp rows, RTL', () {
    for (final (width, height) in [
      (360.0, 2400.0),
      (600.0, 1600.0),
      (840.0, 1600.0),
      (1024.0, 1400.0),
      (1440.0, 1400.0),
    ]) {
      for (final rtl in [false, true]) {
        testWidgets('${width.toInt()} x2.0${rtl ? ' RTL' : ''}', (
          tester,
        ) async {
          final cubit = TextSizeCubit(_MemoryTextSize());
          addTearDown(cubit.close);
          final rig = SettingsTabletRig();
          await rig.pump(
            tester,
            width: width,
            height: height,
            textScale: 2,
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            location: '/settings?c=privacy',
            flags: {...kSettingsTabletFlags, ..._prefsFlags, ..._privacyFlags},
            ownPrivacy: _store(),
            textSize: cubit,
            notifications: notifications,
          );
          expect(tester.takeException(), isNull);
          for (final row in tester.widgetList(find.byType(SettingsRow))) {
            expect(
              tester.getSize(find.byWidget(row)).height,
              greaterThanOrEqualTo(48),
            );
          }
          // The pills wrap rather than clip: each label is whole.
          for (final pill in tester.widgetList<AppFilterPill>(
            find.byType(AppFilterPill),
          )) {
            final text = find.descendant(
              of: find.byWidget(pill),
              matching: find.text(pill.label),
            );
            final paragraph = tester.renderObject<RenderParagraph>(text);
            expect(paragraph.didExceedMaxLines, isFalse, reason: pill.label);
          }
        });
      }
    }
  });

  group('desktop (>= 1200): the categories master with the new pages', () {
    for (final width in [1200.0, 1440.0]) {
      testWidgets('${width.toInt()}: Notifications and Message settings', (
        tester,
      ) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 1400,
          flags: {...kSettingsTabletFlags, ..._prefsFlags, ..._privacyFlags},
          ownPrivacy: _store(),
          notifications: notifications,
        );
        Finder inMaster(Finder f) => inCategoriesPane(f);
        String? selected() => selectedInCategoriesPane(tester);
        Finder inDetail(Finder f) => find.descendant(
          of: find.byType(SettingsDesktopDetail),
          matching: f,
        );

        // The Notifications category: its page is the push switches.
        await _tap(tester, inMaster(_category('Notifications')));
        expect(rig.uri.toString(), '/settings?c=notifications');
        expect(selected(), 'Notifications');
        expect(
          [
            for (final row in tester.widgetList<SettingsRow>(
              inDetail(find.byType(SettingsRow)),
            ))
              row.title,
          ],
          // Messages shows with the messaging flag (_privacyFlags).
          [
            'Pause all',
            'Quiet hours',
            'Mentions and replies',
            'Likes and reposts',
            'Followers',
            'Messages',
          ],
        );

        // A leaf of Privacy and safety opens in the detail; its category stays.
        await _tap(tester, inMaster(_category('Privacy and safety')));
        await _tap(tester, inDetail(_row(kMessageSettingsTitle)));
        expect(rig.uri.path, AppRouter.messageSettingsPath);
        expect(findCategoriesPane(), findsOneWidget);
        expect(selected(), 'Privacy and safety');
        expect(_row('Everyone'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('${width.toInt()}: the Notifications leaf selects its '
          'category', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 1400,
          location: AppRouter.notificationSettingsPath,
          flags: {...kSettingsTabletFlags, ..._prefsFlags},
          notifications: notifications,
        );
        expect(selectedInCategoriesPane(tester), 'Notifications');
        expect(find.text('Notification settings'), findsOneWidget);
      });
    }
  });

  group('R4 review', () {
    testWidgets('UX 6: back from Scheduled posts reloads the count', (
      tester,
    ) async {
      var calls = 0;
      when(
        () => postsRepo.listScheduledPosts(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer(
        (_) async => posts.ListScheduledPostsResponse(
          scheduledPosts: [
            if (calls++ == 0)
              posts.ScheduledPost(
                status: posts.ScheduledPostStatus.SCHEDULED_POST_STATUS_PENDING,
              ),
          ],
        ),
      );
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 360,
        location: '/settings?c=account',
        posts: postsRepo,
      );
      expect(
        tester.widget<SettingsRow>(_row('Scheduled posts')).subtitle,
        '1 post waiting',
      );
      await _tap(tester, _row('Scheduled posts'));
      expect(find.text('Scheduled stub'), findsOneWidget);
      rig.router.pop();
      await tester.pumpAndSettle();
      expect(
        tester.widget<SettingsRow>(_row('Scheduled posts')).subtitle,
        isNull,
      );
      expect(calls, 2);
    });

    for (final (scale, note) in [(1.0, false), (1.5, false), (2.0, true)]) {
      testWidgets('UX 10: device text x$scale ${note ? 'notes' : 'no note'}', (
        tester,
      ) async {
        final cubit = TextSizeCubit(_MemoryTextSize());
        addTearDown(cubit.close);
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: 360,
          height: 3000,
          location: '/settings?c=display',
          textScale: scale,
          textSize: cubit,
        );
        expect(
          find.text('Your device text size is already large.'),
          note ? findsOneWidget : findsNothing,
        );
      });
    }
  });
}
