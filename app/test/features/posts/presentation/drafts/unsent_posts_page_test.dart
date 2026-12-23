import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/presentation/composer/post_sender.dart';
import 'package:dzeroth/features/posts/presentation/drafts/drafts_screen.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_drafts_repository.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/scheduled_fixtures.dart';

// Unsent posts: one page for what waits on this device and what is scheduled.
// A post that could not be sent comes first, scheduled ones by day.

class _MockSender extends Mock implements PostSender {}

class _MockPosts extends Mock implements PostsRepository {}

void main() {
  // Dates are built from the real clock, never fixed (the fixed-date guard).
  final now = DateTime.now();
  DateTime day(int days, [int hour = 9]) =>
      DateTime(now.year, now.month, now.day + days, hour);

  late PendingPostsCubit pending;
  late _MockSender sender;
  late _MockPosts posts;

  ComposerDraft draft(String id, String text) => ComposerDraft(
    id: id,
    uid: 'uid-1',
    text: text,
    createdAt: now.subtract(const Duration(minutes: 9)),
    updatedAt: now.subtract(const Duration(minutes: 5)),
  );

  PendingPost failed(
    String id, {
    String text = 'New Year ride: who is in?',
    PendingPostStatus status = PendingPostStatus.failed,
    String? draftId,
    bool needsVerify = false,
    bool canRetry = true,
  }) => PendingPost(
    localId: id,
    text: text,
    author: common.AuthorSnapshot(userId: 'uid-1', handle: 'me'),
    createdAt: now,
    status: status,
    error: status == PendingPostStatus.failed
        ? 'Not sent. You were offline.'
        : null,
    draftId: draftId,
    needsVerify: needsVerify,
    canRetry: canRetry,
  );

  setUp(() {
    pending = PendingPostsCubit();
    sender = _MockSender();
    posts = _MockPosts();
    when(() => sender.retry(any())).thenAnswer((_) async {});
    when(() => sender.release(any())).thenAnswer((_) async => null);
    when(() => sender.edit(any())).thenAnswer((_) async => null);
  });
  tearDown(() => pending.close());

  Future<void> open(
    WidgetTester tester, {
    List<ComposerDraft> drafts = const [],
    List<pb.ScheduledPost> scheduled = const [],
    bool scheduledTab = false,
    bool draftsOn = true,
    Set<String> flags = const {kFeaturePosts, kFeatureScheduledPosts},
    Size size = const Size(390, 844),
    String more = '',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(
      () => posts.listScheduledPosts(
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer(
      (_) async => pb.ListScheduledPostsResponse(
        scheduledPosts: scheduled,
        nextPageToken: more,
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => DraftsScreen(
            scheduledTab: scheduledTab,
            draftsOn: draftsOn,
            now: () => now,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<DraftsRepository>.value(
            value: FakeDraftsRepository(drafts: drafts),
          ),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<PostSender>.value(value: sender),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: signedInAuthBloc()),
            BlocProvider<PendingPostsCubit>.value(value: pending),
            BlocProvider<OnboardingBloc>.value(
              value: onboardingWithFlags(flags),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildAppTheme(brightness: Brightness.light),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Drafts', () {
    testWidgets('a post that was not sent comes first, says why in red and '
        'offers Retry', (tester) async {
      pending.add(failed('p1'));
      await open(tester, drafts: [draft('a', 'Coffee before work?')]);

      final why = find.text('Not sent. You were offline.');
      expect(
        tester.getTopLeft(find.text('New Year ride: who is in?')).dy,
        lessThan(tester.getTopLeft(find.text('Coffee before work?')).dy),
      );
      final scheme = Theme.of(tester.element(why)).colorScheme;
      expect(tester.widget<Text>(why).style?.color, scheme.error);
      await tester.tap(find.widgetWithText(AppPillButton, 'Retry'));
      verify(() => sender.retry('p1')).called(1);
    });

    testWidgets('its draft is not listed a second time', (tester) async {
      pending.add(failed('p1', text: 'Same words', draftId: 'a'));
      await open(tester, drafts: [draft('a', 'Same words')]);
      expect(find.text('Same words'), findsOneWidget);
      expect(find.text('Drafts, 1'), findsOneWidget);
    });

    testWidgets('one that waits for a connection says so, with no button', (
      tester,
    ) async {
      pending.add(failed('p1', status: PendingPostStatus.waiting));
      await open(tester);
      expect(find.text('Waiting for connection'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text(kDraftsEmptyTitle), findsNothing);
    });

    testWidgets('one the server refuses is edited, not retried', (
      tester,
    ) async {
      pending.add(failed('p1', canRetry: false));
      await open(tester);
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.widgetWithText(AppPillButton, 'Edit'));
      await tester.pump();
      verify(() => sender.edit('p1')).called(1);
    });

    testWidgets('its menu dismisses it', (tester) async {
      pending.add(failed('p1'));
      await open(tester);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dismiss'));
      await tester.pump();
      verify(() => sender.release('p1')).called(1);
    });

    testWidgets('the tab counts them; the 30-day note ends the list', (
      tester,
    ) async {
      await open(tester, drafts: [draft('a', 'One'), draft('b', 'Two')]);
      expect(find.text('Drafts, 2'), findsOneWidget);
      // The other tab's list is not asked for, so its number is not known.
      expect(find.text('Scheduled'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(kDraftsRetentionNote)).dy,
        greaterThan(tester.getTopLeft(find.text('Two')).dy),
      );
    });

    testWidgets('a draft is deleted from its menu, after a question', (
      tester,
    ) async {
      await open(tester, drafts: [draft('a', 'One'), draft('b', 'Two')]);
      await tester.tap(find.byTooltip('More options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsent posts?'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.text('One'), findsNothing);
      expect(find.text('Two'), findsOneWidget);
      expect(find.text('Drafts, 1'), findsOneWidget);
    });

    testWidgets('Select is there only with something to select', (
      tester,
    ) async {
      await open(tester);
      expect(find.widgetWithText(AppPillButton, 'Select'), findsNothing);
      await open(tester, drafts: [draft('a', 'One')]);
      expect(find.widgetWithText(AppPillButton, 'Select'), findsOneWidget);
    });
  });

  group('Scheduled', () {
    final items = [
      scheduledPost(1, text: 'Tomorrow early', publishAt: day(1)),
      scheduledPost(2, text: 'Tomorrow late', publishAt: day(1, 18)),
      scheduledPost(3, text: 'Next week', publishAt: day(9)),
    ];

    testWidgets('grouped by day, the clock in the row', (tester) async {
      await open(tester, scheduled: items, scheduledTab: true);
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      final tomorrow = 'Tomorrow, ${DateFormat.MMMd().format(day(1))}';
      final later = find.textContaining(DateFormat.MMMd().format(day(9)));
      expect(find.text(tomorrow), findsOneWidget);
      expect(top(tomorrow), lessThan(top('Tomorrow early')));
      expect(top('Tomorrow early'), lessThan(top('Tomorrow late')));
      expect(tester.getTopLeft(later).dy, greaterThan(top('Tomorrow late')));
      expect(tester.getTopLeft(later).dy, lessThan(top('Next week')));
      expect(find.text(DateFormat.jm().format(day(1, 18))), findsOneWidget);
      expect(find.text('Scheduled, 3'), findsOneWidget);
    });

    testWidgets('more to load: the number says there are more', (tester) async {
      await open(tester, scheduled: items, scheduledTab: true, more: 'next');
      expect(find.text('Scheduled, 3+'), findsOneWidget);
    });

    testWidgets('the row menu holds Edit, Post now and Cancel', (tester) async {
      await open(tester, scheduled: [items.first], scheduledTab: true);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      for (final label in ['Edit', 'Post now', 'Cancel scheduled post']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('Cancel scheduled post'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this scheduled post?'), findsOneWidget);
    });

    testWidgets('scheduling off: the menu only cancels', (tester) async {
      await open(
        tester,
        scheduled: [items.first],
        scheduledTab: true,
        flags: const {kFeaturePosts},
      );
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel scheduled post'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Post now'), findsNothing);
    });

    testWidgets('a failed one comes first, with its reason and Dismiss', (
      tester,
    ) async {
      await open(
        tester,
        scheduled: [items.first, failedScheduledPost(5)],
        scheduledTab: true,
      );
      expect(
        tester.getTopLeft(find.text('Not sent')).dy,
        lessThan(tester.getTopLeft(find.text('Tomorrow early')).dy),
      );
      expect(find.widgetWithText(AppPillButton, 'Dismiss'), findsOneWidget);
    });

    testWidgets('drafts off: the same list, no tabs', (tester) async {
      await open(tester, scheduled: items, scheduledTab: true, draftsOn: false);
      expect(find.text('Scheduled posts'), findsOneWidget);
      expect(find.textContaining('Drafts'), findsNothing);
      expect(find.text('Tomorrow early'), findsOneWidget);
    });
  });
}
