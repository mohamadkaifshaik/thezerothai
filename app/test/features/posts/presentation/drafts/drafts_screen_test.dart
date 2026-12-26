import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/presentation/drafts/drafts_screen.dart';
import 'package:dzeroth/features/posts/presentation/drafts/draft_row.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/inputs/app_segmented_choice.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dzeroth/features/posts/presentation/composer/post_sender.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/posts/presentation/shared/unsent_post_layout.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/pending/pending_post_status_row.dart';
import 'package:dzeroth/shared/widgets/post/pending/pending_posts_section.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/fakes/fake_drafts_repository.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/scheduled_fixtures.dart';

class _MockSender extends Mock implements PostSender {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockPostsRepository extends Mock implements PostsRepository {}

/// `/drafts`: the Unsent posts tab over the device's drafts,
/// the Scheduled tab around the list, Edit mode with bulk delete, the
/// empty state, opening a draft, and layout across widths, themes and text
/// scales.
/// The rows that are checkboxes now (Select mode).
Finder checkboxes() =>
    find.byWidgetPredicate((w) => w is UnsentRow && w.selected != null);

void main() {
  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  // Dates are built from the real clock, never fixed (the fixed-date guard).
  final now = DateTime.now();

  ComposerDraft draft(
    String id,
    String text, {
    int minutesAgo = 5,
    String uid = 'uid-1',
    DraftPoll? poll,
  }) => ComposerDraft(
    id: id,
    uid: uid,
    text: text,
    poll: poll,
    createdAt: now.subtract(Duration(minutes: minutesAgo + 1)),
    updatedAt: now.subtract(Duration(minutes: minutesAgo)),
  );

  late FakeDraftsRepository drafts;
  late _MockPostsRepository posts;
  late _MockAuthBloc auth;
  late GoRouter router;
  String? picked;

  setUp(() {
    drafts = FakeDraftsRepository();
    posts = _MockPostsRepository();
    auth = _MockAuthBloc();
    picked = null;
    when(
      () => posts.listScheduledPosts(
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((_) async => pb.ListScheduledPostsResponse());
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: user,
      ),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool scheduledTab = false,
    bool pickMode = false,
    Set<String> flags = kScheduledListOnly,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('came from')),
        ),
        GoRoute(
          path: '/drafts',
          builder: (context, state) => DraftsScreen(
            scheduledTab: scheduledTab,
            pickMode: pickMode,
            now: () => now,
          ),
        ),
        GoRoute(
          path: '/compose',
          builder: (context, state) => Scaffold(
            body: Text('composer ${state.uri.queryParameters['draft']}'),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<DraftsRepository>.value(value: drafts),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, stack) {},
          ),
        ],
        child: BlocProvider<AuthBloc>.value(
          value: auth,
          child: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags(flags),
            child: MaterialApp.router(
              routerConfig: router,
              theme: buildAppTheme(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
    unawaited(
      router.push<String>('/drafts', extra: pickMode).then((id) => picked = id),
    );
    await tester.pumpAndSettle();
  }

  void seed() => drafts.rows.addAll([
    draft('0000000000000001', 'First thought', minutesAgo: 3),
    draft(
      '0000000000000002',
      'Lunch?',
      minutesAgo: 90,
      poll: const DraftPoll(choices: ['Tacos', 'Soup'], durationMinutes: 1440),
    ),
    draft('0000000000000003', 'Someone else', uid: 'uid-2'),
  ]);

  testWidgets(
    'memory-only post announces loss, copies full text by keyboard and retries storage',
    (tester) async {
      final pending = PendingPostsCubit();
      addTearDown(pending.close);
      final sender = _MockSender();
      const text = 'First line\nA long second line beyond the preview length.';
      pending.add(
        PendingPost(
          localId: 'local',
          text: text,
          author: common.AuthorSnapshot(userId: user.uid),
          createdAt: now,
          status: PendingPostStatus.failed,
          storage: PendingPostStorage.saveFailed,
        ),
      );
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepositoryProvider<PostSender>.value(
              value: sender,
              child: BlocProvider.value(
                value: pending,
                child: const PendingPostsSection(),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining(kMemoryOnlyWarning), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(kMemoryOnlyWarning))),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Retry saving .* on this device')),
        findsOneWidget,
      );
      // Dismiss, then Copy text.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(copied, text);
      await tester.tap(find.text('Retry saving'));
      verify(() => sender.retrySaving('local')).called(1);
      verifyNever(() => sender.retry('local'));
      expect(find.textContaining(kMemoryOnlyWarning), findsOneWidget);
      pending.update(
        'local',
        (p) => p.copyWith(storage: PendingPostStorage.full),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(kMemoryOnlyWarning), findsNothing);
      expect(find.text('Retry saving'), findsNothing);
      expect(find.textContaining('Saved on this device.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  group('Unsent posts tab', () {
    testWidgets('lists this account only, newest edit first, keyed rows', (
      tester,
    ) async {
      seed();
      await open(tester);
      expect(find.byType(DraftRow), findsNWidgets(2));
      expect(find.text('First thought'), findsOneWidget);
      expect(find.text('Lunch?'), findsOneWidget);
      expect(find.text('Someone else'), findsNothing);
      final ys = [
        tester.getTopLeft(find.text('First thought')).dy,
        tester.getTopLeft(find.text('Lunch?')).dy,
      ];
      expect(ys[0], lessThan(ys[1]));
      expect(find.byKey(const ValueKey('draft-0000000000000001')), findsOne);
    });

    testWidgets('a row shows a poll badge and the relative time', (
      tester,
    ) async {
      seed();
      await open(tester);
      expect(find.text('Edited 3 min ago'), findsOneWidget);
      expect(find.text('Edited 1 hour ago, with a poll'), findsOneWidget);
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('Lunch\\?\\. Edited .* ago, with a poll')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a row says that a plan is attached', (tester) async {
      drafts.rows.add(
        draft('0000000000000009', 'Weekend loop', minutesAgo: 90).copyWith(
          plan: const DraftPlan(id: '1234567890123456789', title: 'Ride'),
        ),
      );
      await open(tester);
      expect(find.text('Edited 1 hour ago, plan attached'), findsOneWidget);
    });

    testWidgets('tapping a row opens the composer on that draft id', (
      tester,
    ) async {
      seed();
      await open(tester);
      await tester.tap(find.text('First thought'));
      await tester.pumpAndSettle();
      expect(find.text('composer 0000000000000001'), findsOneWidget);
    });

    testWidgets('from the composer (pick mode) a tap pops with the id', (
      tester,
    ) async {
      seed();
      await open(tester, pickMode: true);
      await tester.tap(find.text('Lunch?'));
      await tester.pumpAndSettle();
      expect(picked, '0000000000000002');
      expect(find.text('came from'), findsOneWidget);
    });

    testWidgets('shows the 30-day note; scheduled posts are not drafts', (
      tester,
    ) async {
      drafts.rows.add(draft('a', 'one'));
      await open(tester);
      expect(find.text(kDraftsRetentionNote), findsOneWidget);
      expect(kDraftsRetentionNote, contains('30 days'));
      expect(kDraftExpiry, const Duration(days: 30));
      // Scheduled posts live on the server and are not purged here.
      expect(drafts.purged, ['uid-1']);
    });

    testWidgets('an expired draft is purged on open and never shown', (
      tester,
    ) async {
      drafts.rows
        ..add(draft('fresh', 'fresh one'))
        ..add(
          ComposerDraft(
            id: 'old',
            uid: 'uid-1',
            text: 'stale one',
            createdAt: now.subtract(const Duration(days: 40)),
            updatedAt: now.subtract(const Duration(days: 31)),
          ),
        );
      await open(tester);
      expect(drafts.purged, ['uid-1']);
      expect(find.text('fresh one'), findsOneWidget);
      expect(find.text('stale one'), findsNothing);
      expect(await drafts.read('uid-1', 'old'), isNull);
    });

    testWidgets('empty: centered guidance, nothing to select', (tester) async {
      await open(tester);
      expect(find.text(kDraftsEmptyTitle), findsOneWidget);
      expect(find.text(kDraftsEmptyBody), findsOneWidget);
      expect(find.text('Select'), findsNothing);
    });

    testWidgets('does not call the server for the Unsent tab', (tester) async {
      seed();
      await open(tester);
      verifyNever(
        () => posts.listScheduledPosts(
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      );
    });

    testWidgets('Back leaves the screen', (tester) async {
      seed();
      await open(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('came from'), findsOneWidget);
    });
  });

  group('Select mode', () {
    testWidgets('Select shows checkboxes; Done hides them', (tester) async {
      seed();
      await open(tester);
      expect(checkboxes(), findsNothing);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      expect(checkboxes(), findsNWidgets(2));
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(checkboxes(), findsNothing);
    });

    testWidgets('a tap selects instead of opening; Delete needs a choice', (
      tester,
    ) async {
      seed();
      await open(tester);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      AppPillButton delete() =>
          tester.widget(find.widgetWithText(AppPillButton, 'Delete'));
      expect(delete().onPressed, isNull);
      await tester.tap(find.text('Lunch?'));
      await tester.pumpAndSettle();
      expect(find.text('composer 0000000000000002'), findsNothing);
      expect(
        tester.widget<UnsentRow>(checkboxes().last).selected,
        isTrue,
        reason: 'the second row is selected',
      );
      expect(
        tester
            .widget<AppPillButton>(
              find.widgetWithText(AppPillButton, 'Delete (1)'),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('Select all, then Delete asks "Discard unsent posts?"', (
      tester,
    ) async {
      seed();
      await open(tester);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('Deselect all'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'Delete (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsent posts?'), findsOneWidget);
      // Keep: nothing is removed.
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(drafts.rows.where((d) => d.uid == 'uid-1'), hasLength(2));
      // Discard: both go, and the other account's row stays.
      await tester.tap(find.widgetWithText(AppPillButton, 'Delete (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(drafts.rows.map((d) => d.id), ['0000000000000003']);
      expect(find.text(kDraftsEmptyTitle), findsOneWidget);
      expect(find.text('2 unsent posts discarded.'), findsOneWidget);
    });

    testWidgets('deleting one keeps the rest and leaves Select mode', (
      tester,
    ) async {
      seed();
      await open(tester);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First thought'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Delete (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.text('First thought'), findsNothing);
      expect(find.text('Lunch?'), findsOneWidget);
      expect(find.text('Unsent post discarded.'), findsOneWidget);
      expect(checkboxes(), findsNothing);
    });

    testWidgets('targets are at least 48dp', (tester) async {
      seed();
      await open(tester);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      for (final finder in [
        find.widgetWithText(AppPillButton, 'Done'),
        find.widgetWithText(AppPillButton, 'Select all'),
        find.widgetWithText(AppPillButton, 'Delete'),
      ]) {
        final size = tester.getSize(finder);
        expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
        expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
      }
    });
  });

  group('Scheduled tab', () {
    testWidgets('opens on Scheduled when asked and loads the list', (
      tester,
    ) async {
      seed();
      await open(tester, scheduledTab: true);
      expect(find.text('Nothing scheduled'), findsOneWidget);
      expect(find.byType(DraftRow), findsNothing);
      verify(
        () => posts.listScheduledPosts(
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).called(1);
    });

    testWidgets('switching tabs swaps the list and clears selection mode', (
      tester,
    ) async {
      seed();
      await open(tester);
      expect(find.text('Select'), findsOneWidget);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      expect(checkboxes(), findsNWidgets(2));
      await tester.tap(find.widgetWithText(InkWell, kDraftsTabScheduled).first);
      await tester.pumpAndSettle();
      expect(find.text('Nothing scheduled'), findsOneWidget);
      expect(find.text('Select'), findsNothing);
      await tester.tap(find.text('$kDraftsTabUnsent, 2'));
      await tester.pumpAndSettle();
      expect(find.text('First thought'), findsOneWidget);
    });

    testWidgets('Post now confirms before publishing from the Scheduled tab', (
      tester,
    ) async {
      final item = scheduledPost(1, media: 1);
      when(
        () => posts.listScheduledPosts(
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).thenAnswer(
        (_) async => pb.ListScheduledPostsResponse(scheduledPosts: [item]),
      );
      when(
        () => posts.publishScheduledPostNow(
          scheduledId: item.scheduledId,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => scheduledPost(
          1,
          status: pb.ScheduledPostStatus.SCHEDULED_POST_STATUS_PUBLISHED,
        ),
      );
      await open(tester, scheduledTab: true, flags: kScheduledActions);
      expect(find.textContaining(', 1 photo'), findsOneWidget);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Post now'));
      await tester.pumpAndSettle();
      expect(find.text('Post this now?'), findsOneWidget);
      await tester.tap(find.text('Post now').last);
      await tester.pumpAndSettle();
      expect(find.text('Your post is out.'), findsOneWidget);
      expect(find.text('Nothing scheduled'), findsOneWidget);
    });

    testWidgets('Select picks pending posts and confirms bulk cancellation', (
      tester,
    ) async {
      final first = scheduledPost(1);
      final second = scheduledPost(2);
      when(
        () => posts.listScheduledPosts(
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).thenAnswer(
        (_) async => pb.ListScheduledPostsResponse(
          scheduledPosts: [first, second, failedScheduledPost(3)],
        ),
      );
      when(
        () => posts.cancelScheduledPost(
          scheduledId: any(named: 'scheduledId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => scheduledPost(
          1,
          status: pb.ScheduledPostStatus.SCHEDULED_POST_STATUS_CANCELLED,
        ),
      );
      await open(tester, scheduledTab: true);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      expect(checkboxes(), findsNWidgets(2));
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel 2 scheduled posts?'), findsOneWidget);
      await tester.tap(find.text('Cancel posts'));
      await tester.pumpAndSettle();
      final removed = verify(
        () => posts.cancelScheduledPost(
          scheduledId: captureAny(named: 'scheduledId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).captured;
      expect(removed, [first.scheduledId, second.scheduledId]);
      expect(find.text('2 scheduled posts cancelled.'), findsOneWidget);
      expect(checkboxes(), findsNothing);
    });
    testWidgets('the switcher names both tabs', (tester) async {
      await open(tester);
      final choice = tester.widget<AppSegmentedChoice<int>>(
        find.byType(AppSegmentedChoice<int>),
      );
      expect(choice.choices, [(0, kDraftsTabUnsent), (1, kDraftsTabScheduled)]);
    });
  });

  group('layout', () {
    forEachThemeAndWidth('Unsent posts and Select mode fit', (
      tester,
      env,
    ) async {
      seed();
      drafts.rows.add(
        draft(
          '0000000000000004',
          'A much longer unsent post that goes on and on about nothing in '
              'particular so that the preview has to be cut after three lines '
              'of text at every width and every text size we support.',
          minutesAgo: 2000,
        ),
      );
      await open(
        tester,
        size: env.size,
        brightness: env.brightness,
        textScale: env.textScale,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }, textScales: kMatrixTextScalesLarge);

    forEachThemeAndWidth('the empty state and the Scheduled tab fit', (
      tester,
      env,
    ) async {
      await open(
        tester,
        size: env.size,
        brightness: env.brightness,
        textScale: env.textScale,
      );
      expect(find.text(kDraftsEmptyTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      final scheduledTab = find
          .widgetWithText(InkWell, kDraftsTabScheduled)
          .first;
      await tester.ensureVisible(scheduledTab);
      await tester.tap(scheduledTab);
      await tester.pumpAndSettle();
      expect(find.text('Nothing scheduled'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, textScales: kMatrixTextScalesLarge);
  });
}
