import 'package:dzeroth/features/engagement/presentation/widgets/saved_phone.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/theme_harness.dart';
import '../../../support/helpers/verified_ticks.dart';

const _long =
    'A very long display name that would fill the whole row and much more';

/// The verified tick after the author's name in a phone Saved row (the
/// reposted author's, for a repost).
void main() {
  common.AuthorSnapshot author({
    String name = 'Sami',
    String handle = 'sami',
    bool brand = false,
    bool subscriber = false,
  }) => withTick(
    common.AuthorSnapshot(
      userId: 'u-$handle',
      handle: handle,
      displayName: name,
    ),
    brand: brand,
    subscriber: subscriber,
  );

  pb.PostView post(common.AuthorSnapshot author) => pb.PostView(
    post: pb.Post(postId: '1', text: 'saved words', author: author),
  );

  Future<List<int>> pumpRow(
    WidgetTester tester,
    pb.PostView view, {
    MatrixEnv? env,
  }) async {
    final opened = <int>[];
    await pumpThemed(
      tester,
      SavedPhoneRow(
        view: view,
        onOpen: () => opened.add(1),
        actionLabel: 'Remove',
        onRemove: () {},
      ),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(360, 800),
      textScale: env?.textScale ?? 1,
    );
    return opened;
  }

  for (final (brand, subscriber, kind) in kTickCases) {
    testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(tester, post(author(brand: brand, subscriber: subscriber)));
      expect(shownTick(tester), kind);
      expect(
        find.bySemanticsLabel(RegExp(r'^Verified (subscriber|brand)$')),
        kind == null ? findsNothing : findsOneWidget,
      );
      semantics.dispose();
    });
  }

  testWidgets('a repost shows the reposted author and their tick', (
    tester,
  ) async {
    final view = pb.PostView(
      post: pb.Post(
        postId: '2',
        kind: pb.PostKind.POST_KIND_REPOST,
        author: author(name: 'Reposter', handle: 'rep', brand: true),
        embedded: pb.EmbeddedPost(
          postId: '1',
          text: 'original words',
          author: author(subscriber: true),
        ),
      ),
    );
    await pumpRow(tester, view);
    expect(find.textContaining('Sami', findRichText: true), findsOneWidget);
    expect(shownTick(tester), VerifiedKind.person);
  });

  forEachThemeAndWidth('a long name keeps the tick on screen', (
    tester,
    env,
  ) async {
    await pumpRow(
      tester,
      post(author(name: _long, subscriber: true)),
      env: env,
    );
    expectNoOverflow(tester);
    final tick = tester.getRect(find.byType(VerifiedBadge));
    expect(tick.left, greaterThan(0));
    expect(tick.right, lessThanOrEqualTo(env.size.width));
  }, textScales: kMatrixTextScalesLarge);

  testWidgets('a tap on the tick opens its sheet, not the post', (
    tester,
  ) async {
    final opened = await pumpRow(tester, post(author(brand: true)));
    await tester.tap(find.byType(VerifiedBadge));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedSheet), findsOneWidget);
    expect(opened, isEmpty);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('saved words'));
    await tester.pumpAndSettle();
    expect(opened, [1]);
  });
}
