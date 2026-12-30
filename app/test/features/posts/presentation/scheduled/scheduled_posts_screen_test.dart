import 'package:dzeroth/core/icons/dz_icon.dart';

import 'dart:async';

import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/post_error_messages.dart'
    show kScheduledUnavailableTitle;
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/presentation/drafts/drafts_screen.dart';
import 'package:dzeroth/features/posts/presentation/scheduled/scheduled_posts_list.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/shared/format/scheduled_time.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_notice_banner.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/overlays/app_dialog.dart';

import '../../../../support/fixtures/scheduled_fixtures.dart';
import '../../../../support/fakes/fake_drafts_repository.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/helpers/geometry.dart';

class _MockPostsRepository extends Mock implements PostsRepository {}

/// `/scheduled`: loading, empty, rows, error, load more,
/// refresh, the cancel confirmation, dismiss and the row removal.
void main() {
  late _MockPostsRepository repo;
  late List<String> cancelled;
  late FakeDraftsRepository drafts;

  setUp(() {
    drafts = FakeDraftsRepository();
    repo = _MockPostsRepository();
    cancelled = [];
  });

  pb.ListScheduledPostsResponse page(
    List<pb.ScheduledPost> items, [
    String next = '',
  ]) =>
      pb.ListScheduledPostsResponse(scheduledPosts: items, nextPageToken: next);

  void stubList(
    FutureOr<pb.ListScheduledPostsResponse> Function(String token) a,
  ) {
    when(
      () => repo.listScheduledPosts(
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer(
      (invocation) async => a(invocation.namedArguments[#pageToken] as String),
    );
  }

  void stubCancel([
    pb.ScheduledPost Function(String id)? answer,
    Exception? error,
  ]) {
    when(
      () => repo.cancelScheduledPost(
        scheduledId: any(named: 'scheduledId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((invocation) async {
      final id = invocation.namedArguments[#scheduledId] as String;
      cancelled.add(id);
      if (error != null) throw error;
      return answer?.call(id) ??
          pb.ScheduledPost(
            scheduledId: id,
            status: ScheduledPostStatus.SCHEDULED_POST_STATUS_CANCELLED,
          );
    });
  }

  Future<GoRouter> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool settle = true,
    Set<String> flags = kScheduledListOnly,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('came from')),
        ),
        GoRoute(
          path: '/scheduled',
          builder: (context, state) => const DraftsScreen(draftsOn: false),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: repo),
          RepositoryProvider<DraftsRepository>.value(value: drafts),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, stack) {},
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(
              value: onboardingWithFlags(flags),
            ),
            BlocProvider<AuthBloc>.value(value: signedInAuthBloc()),
          ],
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
    );
    unawaited(router.push('/scheduled'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      // The incoming page fades in from opacity 0, which hides it from semantics.
      await tester.pump(const Duration(milliseconds: 50));
    }
    return router;
  }

  Finder clock(pb.ScheduledPost p) =>
      find.textContaining(formatScheduledClock(p.publishAt.toDateTime()));

  /// Cancel in the menu of the row at [index].
  Future<void> cancelRow(WidgetTester tester, [int index = 0]) async {
    await tester.tap(find.byTooltip('More options').at(index));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel scheduled post'));
    await tester.pumpAndSettle();
  }

  group('states', () {
    testWidgets('loading: a skeleton, announced', (tester) async {
      final handle = tester.ensureSemantics();
      final gate = Completer<pb.ListScheduledPostsResponse>();
      when(
        () => repo.listScheduledPosts(
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).thenAnswer((_) => gate.future);
      await open(tester, settle: false);

      expect(find.bySemanticsLabel('Loading scheduled posts'), findsOneWidget);
      expect(find.text('Nothing scheduled'), findsNothing);
      expect(find.text('Scheduled posts'), findsOneWidget, reason: 'header');
      gate.complete(page([]));
      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets(
      'empty: a heading over a muted line, no illustration, nothing to select',
      (tester) async {
        stubList((_) => page([]));
        await open(tester);

        expect(find.text('Nothing scheduled'), findsOneWidget);
        expect(
          find.text('Schedule a post and it will show up here.'),
          findsOneWidget,
        );
        expect(
          find.byType(DzIcon),
          findsOneWidget,
          reason: 'only the back arrow',
        );
        expect(find.text('Select'), findsNothing);
        expect(
          tester.getCenter(find.text('Nothing scheduled')).dx,
          closeTo(195, 1),
        );
      },
    );

    testWidgets('error: a friendly message and Retry', (tester) async {
      var fail = true;
      stubList(
        (_) => fail
            ? throw const NetworkException('offline')
            : page([scheduledPost(1)]),
      );
      await open(tester);

      expect(
        find.text('No connection. Check your network and try again.'),
        findsOneWidget,
      );
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('scheduled 1'), findsOneWidget);
    });

    testWidgets(
      'FEATURE_DISABLED: "not available", no Retry, a pull recovers',
      (tester) async {
        var off = true;
        stubList(
          (_) => off
              ? throw const FeatureDisabledException(
                  'x',
                  feature: 'scheduled_posts',
                )
              : page([scheduledPost(1, text: 'back again')]),
        );
        await open(tester);

        expect(find.text(kScheduledUnavailableTitle), findsOneWidget);
        expect(find.text(kScheduledUnavailableBody), findsOneWidget);
        expect(find.text('Retry'), findsNothing);
        expect(find.text('Nothing scheduled'), findsNothing);
        expect(
          find.text("This feature isn't available yet."),
          findsNothing,
          reason: 'not the generic error view',
        );
        // Start aligned near the top, like the empty state.
        final heading = tester.getTopLeft(
          find.text(kScheduledUnavailableTitle),
        );
        expect(heading.dx, lessThan(40));
        expect(heading.dy, lessThan(200));

        off = false;
        await tester.fling(
          find.text(kScheduledUnavailableTitle),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();
        expect(find.text('back again'), findsOneWidget);
        expect(find.text(kScheduledUnavailableTitle), findsNothing);
      },
    );

    testWidgets('rows: the clock, the text, a photo count and a menu', (
      tester,
    ) async {
      final first = scheduledPost(1, text: 'first post', media: 2);
      final second = scheduledPost(2, text: 'second post', media: 1);
      stubList((_) => page([first, second]));
      await open(tester);

      expect(clock(first), findsOneWidget);
      expect(find.text('first post'), findsOneWidget);
      expect(find.textContaining(', 2 photos'), findsOneWidget);
      expect(clock(second), findsOneWidget);
      expect(find.textContaining(', 1 photo'), findsOneWidget);
      expect(find.byTooltip('More options'), findsNWidgets(2));
      expect(find.text('Dismiss'), findsNothing);
      // The server order is kept.
      expect(
        tester.getTopLeft(find.text('first post')).dy,
        lessThan(tester.getTopLeft(find.text('second post')).dy),
      );
    });

    testWidgets('a long text is cut at two lines', (tester) async {
      stubList((_) => page([scheduledPost(1, text: 'word ' * 200)]));
      await open(tester);
      final text = tester.widget<Text>(find.textContaining('word word'));
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
    });

    testWidgets('a FAILED row: the due time, the reason, no text, Dismiss', (
      tester,
    ) async {
      final failures = {
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_MEDIA_UNAVAILABLE:
            'An image is no longer available.',
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_QUOTA_EXCEEDED:
            'You reached the daily post limit.',
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_ACCOUNT_RESTRICTED:
            'Your account could not post.',
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_INVALID_CONTENT:
            'The post no longer meets the rules.',
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_EXPIRED:
            'It could not be sent in time.',
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_INTERNAL:
            'Something went wrong.',
        ScheduledPostFailure.SCHEDULED_POST_FAILURE_UNSUPPORTED:
            'Something went wrong.',
      };
      var n = 0;
      final items = [
        for (final f in failures.keys) failedScheduledPost(++n, failure: f),
      ];
      stubList((_) => page(items));
      await open(tester, size: const Size(390, 2400));

      for (final message in failures.values.toSet()) {
        expect(find.text(message), findsWidgets, reason: message);
      }
      expect(find.text('Dismiss'), findsNWidgets(failures.length));
      expect(find.byTooltip('More options'), findsNothing);
      expect(find.textContaining('A post due '), findsWidgets);
      expect(
        find.textContaining('scheduled '),
        findsNothing,
        reason: 'no text',
      );
      expect(find.text('Something went wrong.'), findsNWidgets(2));
    });

    testWidgets('a row reads as one node: text then time; the menu apart', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final item = scheduledPost(1, text: 'hello there');
      stubList((_) => page([item]));
      await open(tester);

      final label =
          'hello there. ${willSendOnText(item.publishAt.toDateTime())}';
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expectMinTarget(tester, find.byTooltip('More options'));
      handle.dispose();
    });
  });

  group('paging and refresh', () {
    testWidgets('scrolling near the end loads the next page', (tester) async {
      stubList(
        (token) => token.isEmpty
            ? page([for (var i = 1; i <= 20; i++) scheduledPost(i)], 'p2')
            : page([scheduledPost(21, text: 'the last one')]),
      );
      await open(tester);
      verify(() => repo.listScheduledPosts(pageToken: '', pageSize: 20))
          .called(1);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2500));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2500));
      await tester.pumpAndSettle();

      verify(() => repo.listScheduledPosts(pageToken: 'p2', pageSize: 20))
          .called(1);
      expect(find.text('the last one'), findsOneWidget);
    });

    testWidgets('a failed page is not asked for again on every scroll tick; '
        'Retry asks once', (tester) async {
      var failPage = true;
      final tokens = <String>[];
      stubList((token) {
        tokens.add(token);
        if (token.isEmpty) {
          return page([for (var i = 1; i <= 20; i++) scheduledPost(i)], 'p2');
        }
        if (failPage) throw const NetworkException('offline');
        return page([scheduledPost(21, text: 'the last one')]);
      });
      await open(tester);

      for (var i = 0; i < 4; i++) {
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -2500),
        );
        await tester.pumpAndSettle();
      }

      // The first page, and the one page that failed: four scroll gestures
      // (dozens of scroll ticks) asked for nothing more.
      expect(tokens, ['', 'p2']);
      expect(find.byType(AppNoticeBanner), findsOneWidget);

      failPage = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(tokens, ['', 'p2', 'p2']);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2500));
      await tester.pumpAndSettle();
      expect(find.text('the last one'), findsOneWidget);
    });

    testWidgets('pull to refresh reloads, also on a short list', (
      tester,
    ) async {
      var round = 0;
      stubList(
        (_) => page([scheduledPost(1, text: round++ == 0 ? 'old' : 'new')]),
      );
      await open(tester);
      expect(find.text('old'), findsOneWidget);

      await tester.fling(find.text('old'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(find.text('new'), findsOneWidget);
      expect(find.text('old'), findsNothing);
    });

    testWidgets('a failed refresh keeps the rows under a banner with Retry', (
      tester,
    ) async {
      var round = 0;
      stubList(
        (_) => round++ == 0
            ? page([scheduledPost(1, text: 'kept')])
            : throw const NetworkException('offline'),
      );
      await open(tester);

      await tester.fling(find.text('kept'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(find.text('kept'), findsOneWidget);
      expect(find.byType(AppNoticeBanner), findsOneWidget);
      expect(
        find.text(
          "You're offline. Showing the scheduled posts already loaded.",
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('Cancel', () {
    testWidgets('asks first: Keep leaves everything as it was', (tester) async {
      stubList((_) => page([scheduledPost(1, text: 'keep me')]));
      stubCancel();
      await open(tester);

      await cancelRow(tester);
      expect(find.text('Cancel this scheduled post?'), findsOneWidget);
      expect(find.text('It will not be sent.'), findsOneWidget);
      expect(find.text('Cancel post'), findsOneWidget);
      expect(find.text('Keep'), findsOneWidget);

      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();

      expect(find.text('keep me'), findsOneWidget);
      expect(cancelled, isEmpty);
    });

    testWidgets('the confirmation is an alert dialog with a red primary '
        'and an outlined secondary pill, both 48dp', (tester) async {
      stubList((_) => page([scheduledPost(1)]));
      await open(tester);
      await cancelRow(tester);

      expect(find.byType(AppDialog), findsOneWidget);
      final primary = tester.widget<AppPillButton>(
        find.widgetWithText(AppPillButton, 'Cancel post'),
      );
      expect(primary.variant, AppButtonVariant.danger);
      expect(find.widgetWithText(AppPillButton, 'Keep'), findsOneWidget);
      expect(
        tester
            .getSize(find.widgetWithText(AppPillButton, 'Cancel post'))
            .height,
        greaterThanOrEqualTo(48),
      );
      // Full width: both pills are as wide as each other.
      expect(
        tester.getSize(find.widgetWithText(AppPillButton, 'Cancel post')).width,
        tester.getSize(find.widgetWithText(AppPillButton, 'Keep')).width,
      );
    });

    testWidgets('Cancel post removes the row at once and says so', (
      tester,
    ) async {
      final gate = Completer<pb.ScheduledPost>();
      stubList(
        (_) => page([
          scheduledPost(1, text: 'drop me'),
          scheduledPost(2, text: 'stay'),
        ]),
      );
      when(
        () => repo.cancelScheduledPost(
          scheduledId: any(named: 'scheduledId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) => gate.future);
      await open(tester);

      await cancelRow(tester);
      await tester.tap(find.text('Cancel post'));
      await tester.pump();
      await tester.pump();
      // Before the server answered.
      expect(find.text('drop me'), findsNothing);
      expect(find.text('stay'), findsOneWidget);

      gate.complete(
        scheduledPost(
          1,
          status: ScheduledPostStatus.SCHEDULED_POST_STATUS_CANCELLED,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Scheduled post cancelled.'), findsOneWidget);
      expect(find.text('stay'), findsOneWidget);
    });

    testWidgets('an error puts the row back and explains', (tester) async {
      stubList((_) => page([scheduledPost(1, text: 'still here')]));
      stubCancel(null, const NetworkException('offline'));
      await open(tester);

      await cancelRow(tester);
      await tester.tap(find.text('Cancel post'));
      await tester.pumpAndSettle();

      expect(find.text('still here'), findsOneWidget);
      expect(
        find.text('No connection. Check your network and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('already sent: the row goes and the user is told', (
      tester,
    ) async {
      stubList((_) => page([scheduledPost(1, text: 'too late')]));
      stubCancel(
        (id) => pb.ScheduledPost(
          scheduledId: id,
          status: ScheduledPostStatus.SCHEDULED_POST_STATUS_PUBLISHED,
        ),
      );
      await open(tester);

      await cancelRow(tester);
      await tester.tap(find.text('Cancel post'));
      await tester.pumpAndSettle();

      expect(find.text('too late'), findsNothing);
      expect(find.text('That post was already sent.'), findsOneWidget);
    });

    testWidgets('already cancelled elsewhere: the row just goes', (
      tester,
    ) async {
      stubList((_) => page([scheduledPost(1, text: 'gone')]));
      stubCancel();
      await open(tester);

      await cancelRow(tester);
      await tester.tap(find.text('Cancel post'));
      await tester.pumpAndSettle();

      expect(find.text('gone'), findsNothing);
      expect(find.text('Nothing scheduled'), findsOneWidget);
    });
  });

  group('Dismiss', () {
    testWidgets('no confirmation: the row goes, nothing to undo', (
      tester,
    ) async {
      final failed = failedScheduledPost(5);
      stubList((_) => page([failed]));
      stubCancel();
      await open(tester);

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.byType(AppDialog), findsNothing);
      expect(cancelled, [failed.scheduledId]);
      expect(find.text('It could not be sent in time.'), findsNothing);
      expect(find.text('Nothing scheduled'), findsOneWidget);
    });

    testWidgets('an error puts it back with dismiss wording', (tester) async {
      stubList((_) => page([failedScheduledPost(5)]));
      stubCancel(null, const UnknownApiException('x'));
      await open(tester);

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.text('It could not be sent in time.'), findsOneWidget);
      expect(
        find.text("Couldn't dismiss that post. Please try again."),
        findsOneWidget,
      );
    });
  });

  group('a long post whose Plus ended', () {
    final long = 'word ' * 100;
    final lapsed = failedScheduledPost(
      5,
      failure: ScheduledPostFailure.SCHEDULED_POST_FAILURE_NEEDS_PLUS,
      text: long,
    );
    const why = 'This post is too long for Free, and your Plus has ended.';
    const flags = {kFeaturePosts, kFeatureDrafts};

    ComposerDraft draft(int n) => ComposerDraft(
      id: 'draft-$n',
      uid: 'uid-1',
      text: 'draft $n',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    testWidgets('says why and shows its text', (tester) async {
      stubList((_) => page([lapsed]));
      await open(tester, flags: flags);
      expect(find.text(why), findsOneWidget);
      expect(find.textContaining('word word'), findsOneWidget);
      expect(find.text('Save as draft'), findsOneWidget);
      expect(find.text('Dismiss'), findsNothing, reason: 'in the menu');
    });

    testWidgets('Save as draft keeps every word, then dismisses the row', (
      tester,
    ) async {
      stubList((_) => page([lapsed]));
      stubCancel((id) {
        // Only once the words are safe on this device.
        expect(drafts.rows.single.text, long);
        return pb.ScheduledPost(
          scheduledId: id,
          status: ScheduledPostStatus.SCHEDULED_POST_STATUS_CANCELLED,
        );
      });
      await open(tester, flags: flags);
      await tester.tap(find.text('Save as draft'));
      await tester.pumpAndSettle();

      expect(drafts.rows.single.text, long);
      expect(drafts.rows.single.uid, 'uid-1');
      expect(cancelled, [lapsed.scheduledId]);
      expect(find.text(why), findsNothing);
      expect(find.text('Saved to drafts.'), findsOneWidget);
    });

    testWidgets('a failed dismiss keeps the row; trying again is safe', (
      tester,
    ) async {
      stubList((_) => page([lapsed]));
      stubCancel(null, const UnknownApiException('x'));
      await open(tester, flags: flags);
      await tester.tap(find.text('Save as draft'));
      await tester.pumpAndSettle();
      expect(find.text(why), findsOneWidget);
      expect(find.textContaining('Saved to drafts. '), findsOneWidget);

      // Edited in the meantime: the second try must not undo it.
      final edited = drafts.rows.single.copyWith(text: 'shorter now');
      drafts.rows
        ..clear()
        ..add(edited);
      stubCancel();
      await tester.tap(find.text('Save as draft'));
      await tester.pumpAndSettle();
      expect(drafts.rows.single.text, 'shorter now');
      expect(find.text(why), findsNothing);
    });

    testWidgets('with 50 drafts already: the row stays and says why', (
      tester,
    ) async {
      drafts.rows.addAll([for (var n = 0; n < kMaxDrafts; n++) draft(n)]);
      stubList((_) => page([lapsed]));
      stubCancel();
      await open(tester, flags: flags);
      await tester.tap(find.text('Save as draft'));
      await tester.pumpAndSettle();

      expect(find.text(kDraftsFullMessage), findsOneWidget);
      expect(find.text(why), findsOneWidget);
      expect(cancelled, isEmpty);
      expect(drafts.rows, hasLength(kMaxDrafts));
      expect(drafts.rows.first.id, 'draft-0', reason: 'no draft was dropped');
    });

    testWidgets('Dismiss asks first, since the text goes', (tester) async {
      stubList((_) => page([lapsed]));
      stubCancel();
      await open(tester, flags: flags);

      Future<void> dismiss() async {
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dismiss'));
        await tester.pumpAndSettle();
        expect(find.text(kDismissKeptTextTitle), findsOneWidget);
      }

      await dismiss();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cancelled, isEmpty);
      expect(find.text(why), findsOneWidget);

      await dismiss();
      await tester.tap(find.widgetWithText(AppPillButton, 'Dismiss'));
      await tester.pumpAndSettle();
      expect(cancelled, [lapsed.scheduledId]);
      expect(drafts.rows, isEmpty);
    });

    testWidgets('with drafts off the text can be copied', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      stubList((_) => page([lapsed]));
      await open(tester);
      expect(find.text('Save as draft'), findsNothing);
      await tester.tap(find.text('Copy text'));
      await tester.pumpAndSettle();
      expect(copied, long);
      expect(cancelled, isEmpty);
      expect(find.text(why), findsOneWidget);
    });
  });

  testWidgets('Back returns to where the user came from', (tester) async {
    stubList((_) => page([]));
    await open(tester);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('came from'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('text x2 on 320dp, ${brightness.name}: every row kind fits', (
      tester,
    ) async {
      stubList(
        (_) => page([
          scheduledPost(1, text: 'word ' * 60, media: 3),
          failedScheduledPost(
            2,
            failure:
                ScheduledPostFailure.SCHEDULED_POST_FAILURE_INVALID_CONTENT,
          ),
          failedScheduledPost(
            3,
            failure: ScheduledPostFailure.SCHEDULED_POST_FAILURE_NEEDS_PLUS,
            text: 'word ' * 60,
          ),
        ]),
      );
      await open(
        tester,
        size: const Size(320, 1600),
        brightness: brightness,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      for (final action in [
        find.byTooltip('More options').first,
        find.byTooltip('More options').last,
        find.widgetWithText(AppPillButton, 'Dismiss'),
        find.widgetWithText(AppPillButton, 'Copy text'),
      ]) {
        final rect = tester.getRect(action);
        expectMinTarget(tester, action);
        expect(rect.right, lessThanOrEqualTo(320));
      }
    });
  }
}
