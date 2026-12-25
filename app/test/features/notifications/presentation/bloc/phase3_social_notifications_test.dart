import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/messages/presentation/widgets/foreground_message_banner.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/notifications_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/social_previews_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockNotificationsRepo extends Mock implements NotificationsRepository {}

class _MemPreviewsStore implements SocialPreviewsStore {
  bool? value;

  @override
  Future<bool?> read() async => value;

  @override
  Future<void> write(bool enabled) async => value = enabled;
}

void main() {
  group('SocialPreviewsCubit', () {
    test(
      'defaults to true, loads persisted value, and saves toggles',
      () async {
        final store = _MemPreviewsStore()..value = false;
        final cubit = SocialPreviewsCubit(store);
        addTearDown(cubit.close);

        expect(cubit.state, isTrue);
        await cubit.load();
        expect(cubit.state, isFalse);

        await cubit.setEnabled(true);
        expect(cubit.state, isTrue);
        expect(store.value, isTrue);
      },
    );
  });

  group('NotificationsCubit.refreshOnPush', () {
    test('bypasses 60s throttle with 2s trailing debounce', () {
      fakeAsync((async) {
        final repo = _MockNotificationsRepo();
        final badge = UnreadBadgeCubit();
        when(() => repo.rateLimitedFor()).thenReturn(null);
        when(() => repo.sinceRefreshAttempt)
            .thenReturn(const Duration(seconds: 5));
        when(() => repo.refresh())
            .thenAnswer((_) async => const NotificationsSnapshot());
        when(() => repo.markSeen(any())).thenAnswer((_) async => null);

        final cubit = NotificationsCubit(repository: repo, badge: badge);

        // Burst of 3 pushes collapses into 1 refresh after 2 seconds:
        cubit.refreshOnPush();
        async.elapse(const Duration(seconds: 1));
        cubit.refreshOnPush();
        async.elapse(const Duration(seconds: 1));
        verifyNever(() => repo.refresh());

        async.elapse(const Duration(seconds: 1));
        verify(() => repo.refresh()).called(1);

        cubit.close();
        badge.close();
      });
    });
  });

  group('ForegroundMessageBanner social alerts', () {
    testWidgets(
      'renders custom social title/subtitle and invokes onOpenRoute',
      (tester) async {
        final alert = ValueNotifier<ForegroundMessageAlert?>(
          const ForegroundMessageAlert(
            id: 1,
            title: 'Alice',
            subtitle: 'Replied to your post',
            route: '/post/p123',
            icon: DzIcons.reply,
          ),
        );
        addTearDown(alert.dispose);

        String? openedRoute;
        var dismissed = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  ForegroundMessageBanner(
                    alert: alert,
                    onOpen: (_) {},
                    onOpenRoute: (route) => openedRoute = route,
                    onDismiss: () {
                      dismissed = true;
                      alert.value = null;
                    },
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Replied to your post'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('foreground-message-banner')),
        );
        await tester.pump();

        expect(dismissed, isTrue);
        expect(openedRoute, '/post/p123');
      },
    );
  });
}
