import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/embedded_post_card.dart';
import 'package:dzeroth/shared/widgets/post/gates/protected_post_box.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/helpers/verified_ticks.dart';

const _long =
    'A very long display name that would fill the whole card and much more';

/// The verified tick after the author's name on posts drawn outside
/// `PostCard`: the quoted post's card and the protected-post box.
void main() {
  common.AuthorSnapshot author({
    String name = 'Quinn',
    bool brand = false,
    bool subscriber = false,
  }) => withTick(
    common.AuthorSnapshot(userId: 'u1', handle: 'quinn', displayName: name),
    brand: brand,
    subscriber: subscriber,
  );

  String spoken(VerifiedKind? kind) =>
      kind == null ? 'Quinn, @quinn' : 'Quinn, ${kind.label}, @quinn';

  test('what a card says of its media: one or many, a photo or a video', () {
    common.MediaRef of(String type) => common.MediaRef(contentType: type);
    expect(spokenMedia(const []), isNull);
    expect(spokenMedia([of('image/webp')]), 'with 1 photo');
    expect(spokenMedia([of('image/webp'), of('image/jpeg')]), 'with 2 photos');
    expect(spokenMedia([of('video/mp4')]), 'with a video');
    expect(spokenMedia([of('image/gif')]), 'with a GIF');
  });

  group('quoted post card', () {
    Future<List<int>> pumpCard(
      WidgetTester tester,
      common.AuthorSnapshot author, {
      MatrixEnv? env,
    }) async {
      final opened = <int>[];
      await pumpThemed(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: EmbeddedPostCard(
            embedded: pb.EmbeddedPost(
              postId: '1',
              author: author,
              text: 'quoted words',
            ),
            onTap: () => opened.add(1),
          ),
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
        await pumpCard(tester, author(brand: brand, subscriber: subscriber));
        expect(shownTick(tester), kind);
        // The card speaks one label: the tick's, once, after the name.
        expect(
          find.bySemanticsLabel(RegExp('^Quoted post by ${spoken(kind)},')),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    forEachThemeAndWidth('a long name gives way to the tick', (
      tester,
      env,
    ) async {
      await pumpCard(tester, author(name: _long, subscriber: true), env: env);
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    }, textScales: kMatrixTextScalesLarge);

    testWidgets('a tap on the tick opens its sheet, not the quoted post', (
      tester,
    ) async {
      final opened = await pumpCard(tester, author(brand: true));
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(opened, isEmpty);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.text('quoted words'));
      await tester.pumpAndSettle();
      expect(opened, [1]);
    });
  });

  group('protected post box', () {
    Future<void> pumpBox(
      WidgetTester tester,
      common.AuthorSnapshot author, {
      MatrixEnv? env,
    }) => pumpThemed(
      tester,
      ProtectedPostBox(author: author),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(360, 800),
      textScale: env?.textScale ?? 1,
    );

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpBox(tester, author(brand: brand, subscriber: subscriber));
        expect(shownTick(tester), kind);
        expect(
          find.bySemanticsLabel(RegExp('^${spoken(kind)},')),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    forEachThemeAndWidth('a long name gives way to the tick', (
      tester,
      env,
    ) async {
      await pumpBox(tester, author(name: _long, brand: true), env: env);
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    }, textScales: kMatrixTextScalesLarge);
  });
}
