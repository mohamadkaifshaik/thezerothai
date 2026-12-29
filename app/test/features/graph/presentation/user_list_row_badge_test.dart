import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/widgets/user_list_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/user/protected_badge.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/fixtures/posts_fixtures.dart';
import '../../../support/fixtures/suggestions_fixtures.dart' show suggestedUser;
import '../../../support/rigs/theme_harness.dart';

class _MockGraph extends Mock implements GraphRepository {}

/// The lock badge on [UserListRow] from `UserListItem.user.is_private`.
void main() {
  final graphRepo = _MockGraph();

  graph.UserListItem item({
    required bool isPrivate,
    String? name,
    graph.FollowState follow = graph.FollowState.FOLLOW_STATE_NONE,
    bool brand = false,
    bool subscriber = false,
  }) {
    final base = suggestedUser(1, follow: follow);
    base.user
      ..isPrivate = isPrivate
      ..verified = brand
      ..subscriptionVerified = subscriber;
    if (name != null) base.user.displayName = name;
    return base;
  }

  Future<void> open(
    WidgetTester tester,
    graph.UserListItem it, {
    MatrixEnv? env,
  }) => pumpThemed(
    tester,
    RepositoryProvider<GraphRepository>.value(
      value: graphRepo,
      child: UserListRow(item: it),
    ),
    brightness: env?.brightness ?? Brightness.light,
    size: env?.size ?? const Size(360, 400),
    textScale: env?.textScale ?? 1.0,
  );

  const long =
      'A very long display name that would fill the whole row and then some';

  forEachThemeAndWidth('a protected row shows the badge, fits, keeps 48dp', (
    tester,
    env,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, item(isPrivate: true, name: long), env: env);

    expectNoOverflow(tester);
    expect(find.byType(ProtectedBadge), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Protected account')), findsWidgets);
    expectMinTarget(tester, find.byType(FollowPill));

    // The badge stays on screen and never touches the button.
    final badge = tester.getRect(find.byType(ProtectedBadge));
    final button = tester.getRect(find.byType(FollowPill));
    expect(badge.overlaps(button), isFalse);
    expect(badge.right, lessThanOrEqualTo(env.size.width));
    semantics.dispose();
  }, textScales: kMatrixTextScalesLarge);

  forEachThemeAndWidth('a public row shows no badge and no privacy text', (
    tester,
    env,
  ) async {
    await open(tester, item(isPrivate: false), env: env);

    expectNoOverflow(tester);
    expect(find.byType(ProtectedBadge), findsNothing);
    expect(findDz(DzIcons.lock), findsNothing);
    expect(
      find.textContaining(RegExp('public|protected', caseSensitive: false)),
      findsNothing,
    );
  }, textScales: kMatrixTextScalesLarge);

  for (final state in [
    graph.FollowState.FOLLOW_STATE_NONE,
    graph.FollowState.FOLLOW_STATE_REQUESTED,
    graph.FollowState.FOLLOW_STATE_FOLLOWING,
  ]) {
    for (final scale in [1.3, 2.0]) {
      testWidgets('badge with ${state.name} at 360dp x$scale clears the '
          'button', (tester) async {
        await open(
          tester,
          item(isPrivate: true, name: long, follow: state),
          env: MatrixEnv(
            brightness: Brightness.dark,
            size: const Size(360, 800),
            textScale: scale,
          ),
        );
        expectNoOverflow(tester);
        expect(find.byType(ProtectedBadge), findsOneWidget);
        final button = find.byWidgetPredicate((w) => w is FollowPill);
        expectMinTarget(tester, button);
        expect(
          tester
              .getRect(find.byType(ProtectedBadge))
              .overlaps(tester.getRect(button)),
          isFalse,
        );
      });
    }
  }

  // Every FollowButton state fits the row across the whole matrix
  // (the outlined Requested / Following used to overflow at 360dp x2.0).
  for (final state in [
    graph.FollowState.FOLLOW_STATE_NONE,
    graph.FollowState.FOLLOW_STATE_REQUESTED,
    graph.FollowState.FOLLOW_STATE_FOLLOWING,
  ]) {
    for (final private in [true, false]) {
      forEachThemeAndWidth(
        '${state.name} private=$private fits, 48dp, badge when private',
        (tester, env) async {
          await open(
            tester,
            item(isPrivate: private, name: long, follow: state),
            env: env,
          );
          expectNoOverflow(tester);
          expect(
            find.byType(ProtectedBadge),
            private ? findsOneWidget : findsNothing,
          );
          final button = find.byWidgetPredicate((w) => w is FollowPill);
          expectMinTarget(tester, button);
          expect(
            tester.getRect(button).right,
            lessThanOrEqualTo(env.size.width),
          );
          // The label is never scaled down: it renders at the user's text
          // scale and no FittedBox sits in the button.
          expect(
            find.descendant(of: button, matching: find.byType(FittedBox)),
            findsNothing,
          );
          final label = tester.renderObject<RenderParagraph>(
            find.descendant(of: button, matching: find.byType(RichText)),
          );
          expect(label.textScaler.scale(10), closeTo(10 * env.textScale, 0.01));
          expect(label.didExceedMaxLines, isFalse);
        },
        textScales: kMatrixTextScalesLarge,
      );
    }
  }

  group('the control wraps under the name only when it must', () {
    final textFinder = find.text('@user1');

    testWidgets('inline at 360dp x1.0: beside the name, centred', (
      tester,
    ) async {
      await open(tester, item(isPrivate: true, name: long));
      final button = tester.getRect(find.byType(FollowPill));
      final name = tester.getRect(textFinder);
      expect(button.left, greaterThanOrEqualTo(name.right));
      expectNoOverflow(tester);
    });

    for (final state in [
      graph.FollowState.FOLLOW_STATE_REQUESTED,
      graph.FollowState.FOLLOW_STATE_FOLLOWING,
    ]) {
      testWidgets('${state.name} at 360dp x2.0 sits under the name and '
          'handle, aligned to the text column', (tester) async {
        await open(
          tester,
          item(isPrivate: true, name: long, follow: state),
          env: const MatrixEnv(
            brightness: Brightness.light,
            size: Size(360, 800),
            textScale: 2.0,
          ),
        );
        expectNoOverflow(tester);
        final button = find.byType(FollowPill);
        expectMinTarget(tester, button);
        final rect = tester.getRect(button);
        final handle = tester.getRect(textFinder);
        expect(rect.top, greaterThanOrEqualTo(handle.bottom - 0.5));
        // Aligned to the text column; one wider than the column (the outlined
        // Following at x2.0) ends at the row's right edge instead.
        if (rect.width <= 344 - handle.left) {
          expect(rect.left, closeTo(handle.left, 0.5));
        } else {
          expect(rect.right, closeTo(344, 0.5));
        }
        expect(rect.right, lessThanOrEqualTo(360));
        expect(find.byType(ProtectedBadge), findsOneWidget);
      });
    }

    testWidgets('a custom trailing follows the same rule', (tester) async {
      tester.view.devicePixelRatio = 1;
      await pumpThemed(
        tester,
        UserListRow(
          item: item(isPrivate: false, name: long),
          trailing: AppPillButton(
            label: 'Unblock',
            variant: AppButtonVariant.outline,
            onPressed: () {},
          ),
        ),
        size: const Size(360, 800),
        textScale: 2.0,
      );
      expectNoOverflow(tester);
      final rect = tester.getRect(find.byType(AppPillButton));
      expect(rect.left, closeTo(tester.getRect(textFinder).left, 0.5));
      expectMinTarget(tester, find.byType(AppPillButton));
    });
  });

  group('the post card keeps its own rule', () {
    pb.PostView view(pb.Visibility visibility, {required bool authorPrivate}) =>
        pb.PostView(
          post: pb.Post(
            postId: postId(7),
            text: 'hello',
            visibility: visibility,
            author: common.AuthorSnapshot(
              userId: 'u-author',
              handle: 'alice',
              displayName: 'Alice A',
              isPrivate: authorPrivate,
            ),
            createdAt: Timestamp.fromDateTime(DateTime.now()),
          ),
        );

    Future<void> card(WidgetTester tester, pb.PostView v) => pumpThemed(
      tester,
      RepositoryProvider<GraphRepository>.value(
        value: graphRepo,
        child: SingleChildScrollView(child: PostCard(view: v)),
      ),
    );

    testWidgets('FOLLOWERS with author.is_private false still shows the lock', (
      tester,
    ) async {
      await card(
        tester,
        view(pb.Visibility.VISIBILITY_FOLLOWERS, authorPrivate: false),
      );
      expect(find.byType(ProtectedBadge), findsOneWidget);
    });

    testWidgets('PUBLIC shows no lock whatever author.is_private says', (
      tester,
    ) async {
      await card(
        tester,
        view(pb.Visibility.VISIBILITY_PUBLIC, authorPrivate: true),
      );
      expect(find.byType(ProtectedBadge), findsNothing);
    });
  });

  // The tick after the name: person for `subscriptionVerified`, brand for
  // `verified` (brand wins), before the lock.
  group('the verified tick', () {
    VerifiedKind? shownKind(WidgetTester tester) {
      final badges = find.byType(VerifiedBadge);
      final count = badges.evaluate().length;
      expect(count, lessThanOrEqualTo(1));
      return count == 0 ? null : tester.widget<VerifiedBadge>(badges).kind;
    }

    for (final (brand, subscriber, kind) in const [
      (false, true, VerifiedKind.plus),
      (true, false, VerifiedKind.brand),
      (true, true, VerifiedKind.brand),
      (false, false, null),
    ]) {
      testWidgets('verified=$brand subscriptionVerified=$subscriber shows '
          '${kind?.name ?? 'no tick'}', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(
          tester,
          item(isPrivate: false, brand: brand, subscriber: subscriber),
        );
        expect(shownKind(tester), kind);
        expect(
          find.bySemanticsLabel(
            RegExp('^(Verified brand|Plus subscriber)\$'),
          ),
          kind == null ? findsNothing : findsOneWidget,
        );
        semantics.dispose();
      });
    }

    forEachThemeAndWidth('a long name with the tick and the lock: the name '
        'gives way, both badges stay, nothing overflows', (tester, env) async {
      await open(
        tester,
        item(isPrivate: true, name: long, subscriber: true),
        env: env,
      );
      expectNoOverflow(tester);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      final lock = tester.getRect(find.byType(ProtectedBadge));
      final name = tester.getRect(find.text(long));
      final button = tester.getRect(find.byType(FollowPill));
      // After the name, before the lock, on screen, clear of the button.
      expect(tick.left, greaterThanOrEqualTo(name.right));
      expect(tick.right, lessThanOrEqualTo(lock.left));
      expect(tick.right, lessThanOrEqualTo(env.size.width));
      expect(tick.overlaps(button), isFalse);
    }, textScales: kMatrixTextScalesLarge);

    testWidgets('the tick keeps the row at its height', (tester) async {
      await open(tester, item(isPrivate: true));
      final plain = tester.getSize(find.byType(UserListRow)).height;
      await open(tester, item(isPrivate: true, subscriber: true));
      expect(find.byType(VerifiedBadge), findsOneWidget);
      expect(tester.getSize(find.byType(UserListRow)).height, plain);
    });

    testWidgets('a tap on the tick opens its sheet; elsewhere the row still '
        'opens the profile', (tester) async {
      var opened = 0;
      await pumpThemed(
        tester,
        RepositoryProvider<GraphRepository>.value(
          value: graphRepo,
          child: UserListRow(
            item: item(isPrivate: false, brand: true),
            onProfileTap: () => opened++,
          ),
        ),
        size: const Size(360, 400),
      );

      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(find.text('Verified brand'), findsOneWidget);
      expect(opened, 0);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsNothing);

      await tester.tap(find.text('@user1'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });
  });
}
