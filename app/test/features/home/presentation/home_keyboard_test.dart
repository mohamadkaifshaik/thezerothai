import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/core/widgets/shell/shell_shortcuts.dart';
import 'package:dzeroth/features/home/presentation/home_screen.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/feed_post_row.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/keyboard_feed_rows.dart';
import 'package:flutter/services.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_push_messaging.dart';
import '../../../support/fakes/fake_push_opt_in_store.dart';
import '../../../support/fixtures/timeline_fixtures.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

const _destinations = [
  AppNavDestination(
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
    label: 'Home',
  ),
  AppNavDestination(
    icon: Icons.notifications_none,
    selectedIcon: Icons.notifications,
    label: 'Notifications',
  ),
];

/// `j` and `k` on the Home feed under the shell's keyboard (roadmap P2-2,
/// W8): the shell's signal reaches the visible `TimelineFeedView`.
void main() {
  const feed = FeedKey.home();
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late _MockOnboardingBloc onboarding;
  late PendingPostsCubit pending;
  late PushCubit push;
  late PushOptInCubit optIn;
  // Taps the bar took.
  final barTaps = <int>[];

  setUpAll(() {
    registerFallbackValue(DevicePlatform.DEVICE_PLATFORM_ANDROID);
  });

  setUp(() {
    barTaps.clear();
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    onboarding = _MockOnboardingBloc();
    pending = PendingPostsCubit();
    final notifications = _MockNotificationsRepository();
    when(() => notifications.enabled).thenReturn(true);
    when(() => notifications.deviceId(any())).thenAnswer((_) async => 'd');
    push = PushCubit(messaging: FakePushMessaging(), repository: notifications);
    optIn = PushOptInCubit(store: FakePushOptInStore(), push: push);
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    final snapshot = snapshotOf([for (var i = 12; i > 0; i--) i]);
    when(() => timeline.cached(feed)).thenAnswer((_) async => snapshot);
    when(() => timeline.refresh(feed)).thenAnswer((_) async => snapshot);
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        enabledFeatures: const {'posts'},
        profile: identity.Profile(userId: 'me', handle: 'me'),
      ),
    );
  });

  tearDown(() async {
    await pending.close();
    await optIn.close();
    await push.close();
  });

  Future<void> open(WidgetTester tester, {required Size size}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<PendingPostsCubit>.value(value: pending),
            BlocProvider<PushCubit>.value(value: push),
            BlocProvider<PushOptInCubit>.value(value: optIn),
          ],
          child: MaterialApp(
            theme: appLightTheme,
            home: ShellShortcuts(
              goShortcuts: const [],
              child: ResponsiveScaffold(
                selectedIndex: 0,
                onDestinationSelected: barTaps.add,
                destinations: _destinations,
                body: const HomeScreen(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The index of the feed row that has the focus, if any.
  int? selected(WidgetTester tester) {
    final rows = find.byType(KeyboardFeedRow).evaluate().toList();
    for (final element in rows) {
      final row = element.widget as KeyboardFeedRow;
      final post = find.descendant(
        of: find.byWidget(row),
        matching: find.byType(FeedPostRow),
      );
      if (Focus.of(tester.element(post)).hasPrimaryFocus) return row.index;
    }
    return null;
  }

  for (final size in const [Size(360, 740), Size(1024, 768), Size(1440, 900)]) {
    testWidgets('j and k step through the posts at ${size.width.toInt()}', (
      tester,
    ) async {
      await open(tester, size: size);
      expect(selected(tester), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pumpAndSettle();
      expect(selected(tester), 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pumpAndSettle();
      expect(selected(tester), 1);
      final second = tester.getRect(
        find.byWidgetPredicate((w) => w is KeyboardFeedRow && w.index == 1),
      );
      expect(second.top, greaterThanOrEqualTo(0));
      expect(second.top, lessThan(size.height / 2));

      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pumpAndSettle();
      expect(selected(tester), 0);
      expect(barTaps, isEmpty);
    });
  }

  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(768, 1024),
    Size(1024, 768),
    Size(1440, 900),
  ]) {
    testWidgets('. takes the Home feed back to its top at '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await open(tester, size: size);
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
        await tester.pumpAndSettle();
      }
      final row0 = find.byWidgetPredicate(
        (w) => w is KeyboardFeedRow && w.index == 0,
      );
      expect(row0, findsNothing, reason: 'j scrolled the first post away');

      await tester.sendKeyEvent(LogicalKeyboardKey.period, character: '.');
      await tester.pumpAndSettle();
      expect(row0, findsOneWidget);
      expect(tester.getRect(row0).top, greaterThanOrEqualTo(0));
      expect(barTaps, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
