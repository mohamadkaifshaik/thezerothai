import 'dart:io';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

class _MockGraphRepository extends Mock implements GraphRepository {}

final _now = DateTime.now().toUtc();

pb.PostView _view({bool brand = false, bool subscriber = false}) => pb.PostView(
  post: pb.Post(
    postId: postId(7),
    text: 'hello',
    author: common.AuthorSnapshot(
      userId: 'u1',
      handle: 'acme',
      displayName: 'Acme',
      verified: brand,
      subscriptionVerified: subscriber,
    ),
    createdAt: Timestamp.fromDateTime(
      _now.subtract(const Duration(minutes: 5)),
    ),
  ),
);

/// The tick after the author's name on a post: person for
/// `subscriptionVerified`, brand for `verified` (brand wins), in the feed
/// row and on the opened post, and the author button reads it out.
void main() {
  late _MockGraphRepository graph;

  setUp(() {
    graph = _MockGraphRepository();
    when(() => graph.cached(any())).thenReturn(null);
  });

  Future<List<String>> open(
    WidgetTester tester,
    pb.PostView view, {
    bool focal = false,
    bool home = false,
    bool reply = false,
  }) async {
    final opened = <String>[];
    await tester.pumpWidget(
      RepositoryProvider<GraphRepository>.value(
        value: graph,
        child: MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: PostCard(
                view: view,
                viewerUserId: 'u0abcdefghijklmnopqrstuvw2',
                now: _now,
                focal: focal,
                homeReferenceStyle: home,
                replyReferenceStyle: reply,
                graphActionsEnabled: false,
                onOpenProfile: opened.add,
              ),
            ),
          ),
        ),
      ),
    );
    return opened;
  }

  VerifiedKind? shownKind(WidgetTester tester) {
    final badges = find.byType(VerifiedBadge);
    final count = badges.evaluate().length;
    expect(count, lessThanOrEqualTo(1));
    return count == 0 ? null : tester.widget<VerifiedBadge>(badges).kind;
  }

  for (final focal in [false, true]) {
    group(focal ? 'opened post' : 'feed row', () {
      testWidgets('person for author.subscriptionVerified', (tester) async {
        await open(tester, _view(subscriber: true), focal: focal);
        expect(shownKind(tester), VerifiedKind.person);
      });

      testWidgets('brand for author.verified', (tester) async {
        await open(tester, _view(brand: true), focal: focal);
        expect(shownKind(tester), VerifiedKind.brand);
      });

      testWidgets('brand when both arrive', (tester) async {
        await open(tester, _view(brand: true, subscriber: true), focal: focal);
        expect(shownKind(tester), VerifiedKind.brand);
      });

      testWidgets('none otherwise', (tester) async {
        await open(tester, _view(), focal: focal);
        expect(shownKind(tester), isNull);
      });
    });
  }

  group('the tick sits on the middle of the name', () {
    // The home feed and replies line the name up on the text baseline: an
    // icon's baseline is its bottom edge, which lifted the tick above the
    // name there (and only there). The test font hides it: measure with the
    // app's fonts and the real icon font.
    setUpAll(() async {
      await loadAppFonts();
      // `flutter test` copies the icon font into the unit test assets (the
      // SDK's own copy is not downloaded everywhere, e.g. on CI).
      final font = [
        File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf'),
        File(
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
          'material_fonts/materialicons-regular.otf',
        ),
      ].firstWhere((f) => f.existsSync());
      final icons = FontLoader('MaterialIcons')
        ..addFont(font.readAsBytes().then(ByteData.sublistView));
      await icons.load();
    });

    for (final (style, home, reply) in [
      ('feed row', false, false),
      ('home feed', true, false),
      ('reply', false, true),
    ]) {
      testWidgets(style, (tester) async {
        await open(tester, _view(subscriber: true), home: home, reply: reply);
        final name = tester.getRect(find.text('Acme'));
        final tick = tester.getRect(find.byType(VerifiedBadge));
        expect(tick.center.dy, moreOrLessEquals(name.center.dy, epsilon: 0.5));
      });
    }
  });

  group('the author button reads the tick', () {
    testWidgets('Verified subscriber', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, _view(subscriber: true));
      expect(
        find.bySemanticsLabel(RegExp(r'^Acme, Verified subscriber, @acme')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp(r'\bverified\b')), findsNothing);
      semantics.dispose();
    });

    testWidgets('Verified brand', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, _view(brand: true, subscriber: true));
      expect(
        find.bySemanticsLabel(RegExp(r'^Acme, Verified brand, @acme')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Verified subscriber')),
        findsNothing,
      );
      semantics.dispose();
    });

    testWidgets('no tick, no word', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, _view());
      expect(find.bySemanticsLabel(RegExp(r'^Acme, @acme')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('verified', caseSensitive: false)),
        findsNothing,
      );
      semantics.dispose();
    });
  });

  testWidgets('tapping the tick opens its sheet, not the profile', (
    tester,
  ) async {
    final opened = await open(tester, _view(brand: true));
    await tester.tap(find.byType(VerifiedBadge));
    await tester.pumpAndSettle();
    expect(find.text('Verified brand'), findsOneWidget);
    expect(opened, isEmpty);
  });
}
