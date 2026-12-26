import 'dart:async';

import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/domain/notifications_feature_flag.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/push_opt_in_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/notifications_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as pb;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import 'package:dzeroth/shared/widgets/post/card/post_list_skeleton.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

class _MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class _MockPostsRepository extends Mock implements PostsRepository {}

class _MockGraphRepository extends Mock implements GraphRepository {}

class _MockOnboardingBloc extends Mock implements OnboardingBloc {}

class _MockPushCubit extends Mock implements PushCubit {}

class _MockPushOptInCubit extends Mock implements PushOptInCubit {}

class _MockUnreadBadgeCubit extends Mock implements UnreadBadgeCubit {}

pb.Notification _replyNotification({
  required String id,
  required String postId,
  required DateTime createdAt,
}) {
  return pb.Notification(
    id: id,
    type: NotificationType.NOTIFICATION_TYPE_REPLY,
    postId: postId,
    actor: common.AuthorSnapshot(
      userId: 'u_alice',
      handle: 'alice',
      displayName: 'Alice',
    ),
    actorCount: 1,
    createdAt: ts.Timestamp.fromDateTime(createdAt),
  );
}

void main() {
  late _MockNotificationsRepository repo;
  late _MockPostsRepository posts;
  late _MockGraphRepository graph;
  late _MockOnboardingBloc onboarding;
  late _MockPushCubit pushCubit;
  late _MockPushOptInCubit pushOptInCubit;
  late _MockUnreadBadgeCubit badgeCubit;

  setUp(() {
    repo = _MockNotificationsRepository();
    posts = _MockPostsRepository();
    graph = _MockGraphRepository();
    onboarding = _MockOnboardingBloc();
    pushCubit = _MockPushCubit();
    pushOptInCubit = _MockPushOptInCubit();
    badgeCubit = _MockUnreadBadgeCubit();

    when(() => onboarding.state).thenReturn(
      const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {kFeatureNotifications},
      ),
    );
    when(() => onboarding.stream).thenAnswer((_) => const Stream.empty());
    when(() => pushCubit.state).thenReturn(const PushState());
    when(() => pushCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => pushOptInCubit.state).thenReturn(const PushOptInState());
    when(() => pushOptInCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => badgeCubit.state).thenReturn(0);
    when(() => badgeCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => repo.rateLimitedFor()).thenReturn(null);
    when(() => repo.lastSnapshot).thenReturn(null);
    when(() => repo.sinceRefresh).thenReturn(const Duration(seconds: 5));
    when(() => repo.sinceRefreshAttempt).thenReturn(const Duration(seconds: 5));
  });

  Widget wrap(Widget child) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<NotificationsRepository>.value(value: repo),
        RepositoryProvider<PostsRepository>.value(value: posts),
        RepositoryProvider<GraphRepository>.value(value: graph),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<PushCubit>.value(value: pushCubit),
          BlocProvider<PushOptInCubit>.value(value: pushOptInCubit),
          BlocProvider<UnreadBadgeCubit>.value(value: badgeCubit),
        ],
        child: MaterialApp(
          theme: appLightTheme,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: child,
          ),
        ),
      ),
    );
  }

  testWidgets(
    'Android shade dismissal (inactive -> resumed) keeps excerpts visible '
    'with zero duplicate subject fetches and no skeleton flash',
    (tester) async {
      final now = DateTime.now().toUtc();
      final n = _replyNotification(
        id: 'n1',
        postId: 'post-42',
        createdAt: now.subtract(const Duration(minutes: 2)),
      );
      final snap = NotificationsSnapshot(
        entries: [
          NotificationEntry.notification('n1', notificationSortKey(n), n),
        ],
        seenAt: now,
      );
      when(() => repo.cached()).thenAnswer((_) async => snap);
      when(() => posts.getPost('post-42')).thenAnswer(
        (_) async => posts_pb.PostView(
          post: posts_pb.Post(postId: 'post-42', text: 'Coffee at 5pm?'),
        ),
      );

      await tester.pumpWidget(wrap(const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.textContaining('Coffee at 5pm?'), findsOneWidget);
      expect(find.byType(PostListSkeleton), findsNothing);
      verify(() => posts.getPost('post-42')).called(1);

      // Simulate pulling down and dismissing the Android notification shade.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      // Excerpt stays visible immediately on the very next frame; no refetch.
      expect(find.textContaining('Coffee at 5pm?'), findsOneWidget);
      expect(find.byType(PostListSkeleton), findsNothing);
      verifyNoMoreInteractions(posts);
    },
  );

  testWidgets(
    'confirmed empty inbox stays empty during refresh without flashing skeleton',
    (tester) async {
      final refreshCompleter = Completer<NotificationsSnapshot>();
      const emptySnap = NotificationsSnapshot(entries: []);
      when(() => repo.cached()).thenAnswer((_) async => emptySnap);
      when(() => repo.sinceRefresh).thenReturn(const Duration(seconds: 5));
      when(() => repo.refresh()).thenAnswer((_) => refreshCompleter.future);

      await tester.pumpWidget(wrap(const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No notifications yet'), findsOneWidget);
      expect(find.byType(PostListSkeleton), findsNothing);

      // Trigger pull-to-refresh while the RPC is still in flight.
      await tester.fling(
        find.byType(CustomScrollView).first,
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('No notifications yet'), findsOneWidget);
      expect(find.byType(PostListSkeleton), findsNothing);

      refreshCompleter.complete(emptySnap);
      await tester.pumpAndSettle();
      expect(find.text('No notifications yet'), findsOneWidget);
    },
  );

  testWidgets(
    'remounting NotificationsScreen renders cached snapshot synchronously '
    'without a loading-skeleton frame',
    (tester) async {
      final now = DateTime.now().toUtc();
      final n = _replyNotification(
        id: 'n1',
        postId: 'post-99',
        createdAt: now.subtract(const Duration(minutes: 5)),
      );
      final snap = NotificationsSnapshot(
        entries: [
          NotificationEntry.notification('n1', notificationSortKey(n), n),
        ],
        seenAt: now,
      );
      when(() => repo.lastSnapshot).thenReturn(snap);
      when(() => repo.cached()).thenAnswer((_) async => snap);
      when(() => posts.getPost('post-99')).thenAnswer(
        (_) async => posts_pb.PostView(
          post: posts_pb.Post(postId: 'post-99', text: 'Cached reply text'),
        ),
      );

      // First mount resolves the subject.
      await tester.pumpWidget(wrap(const NotificationsScreen()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cached reply text'), findsOneWidget);

      // Simulate leaving Notifications (unmount) and returning (remount).
      await tester.pumpWidget(wrap(const SizedBox.shrink()));
      await tester.pump();
      await tester.pumpWidget(wrap(const NotificationsScreen()));
      // On the VERY FIRST frame (before settling), no skeleton flashes and
      // both the row and cached subject are already rendered!
      expect(find.byType(PostListSkeleton), findsNothing);
      expect(find.textContaining('Cached reply text'), findsOneWidget);
      verify(() => posts.getPost('post-99')).called(1);
    },
  );
}
