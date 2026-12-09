import 'package:dzeroth/features/messages/presentation/widgets/thread_info_sheet.dart';
import 'package:dzeroth/features/messages/presentation/widgets/thread_side_boxes.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/encrypted_search_rig.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/fixtures/messaging_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/helpers/verified_ticks.dart';

const _long =
    'A very long display name that would fill the whole header and much more';

/// The verified tick after the peer's name in the chat's info sheet, the
/// side column's peer card and the message search's conversation headers.
void main() {
  common.AuthorSnapshot peer({
    String name = 'Pia',
    bool brand = false,
    bool subscriber = false,
  }) => withTick(
    common.AuthorSnapshot(userId: 'u1', handle: 'pia', displayName: name),
    brand: brand,
    subscriber: subscriber,
  );

  group('chat info sheet', () {
    Future<void> pumpSheet(
      WidgetTester tester,
      common.AuthorSnapshot peer, {
      MatrixEnv? env,
    }) => pumpThemed(
      tester,
      ThreadInfoSheet(
        peer: peer,
        canBlock: true,
        showReport: true,
        canReport: true,
      ),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(400, 800),
      textScale: env?.textScale ?? 1,
    );

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        await pumpSheet(tester, peer(brand: brand, subscriber: subscriber));
        expect(shownTick(tester), kind);
      });
    }

    forEachThemeAndWidth('a long name wraps beside the tick', (
      tester,
      env,
    ) async {
      await pumpSheet(tester, peer(name: _long, subscriber: true), env: env);
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    }, textScales: kMatrixTextScalesLarge);
  });

  group('side column peer card', () {
    Future<void> pumpCard(
      WidgetTester tester,
      common.AuthorSnapshot peer, {
      MatrixEnv? env,
    }) => pumpThemed(
      tester,
      SingleChildScrollView(
        child: ThreadSideBoxes(peer: peer, onViewProfile: () {}),
      ),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(360, 800),
      textScale: env?.textScale ?? 1,
    );

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        await pumpCard(tester, peer(brand: brand, subscriber: subscriber));
        expect(shownTick(tester), kind);
      });
    }

    forEachThemeAndWidth('a long name wraps beside the tick', (
      tester,
      env,
    ) async {
      await pumpCard(tester, peer(name: _long, brand: true), env: env);
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    }, textScales: kMatrixTextScalesLarge);
  });

  group('message search conversation header', () {
    EncryptedSearchRig rig({
      String name = 'Peer c1',
      bool brand = false,
      bool subscriber = false,
    }) {
      final c = conv('c1');
      c.peer.displayName = name;
      withTick(c.peer, brand: brand, subscriber: subscriber);
      return EncryptedSearchRig(
        conversations: [c],
        messages: {
          'c1': [msg(1, text: 'a needle here')],
        },
        openConversations: true,
      );
    }

    Finder header(String name) => find
        .ancestor(of: find.text(name), matching: find.byType(InkWell))
        .first;

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        final r = rig(brand: brand, subscriber: subscriber);
        await r.pump(tester);
        await r.type(tester, 'needle');
        expect(find.text('Peer c1'), findsOneWidget);
        expect(shownTick(tester), kind);
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('a long name gives way to the tick, ${scale}x text', (
        tester,
      ) async {
        final r = rig(name: _long, subscriber: true);
        await r.pump(tester, size: const Size(360, 800), textScale: scale);
        await r.type(tester, 'needle');
        expectNoOverflow(tester);
        expectTickAfterName(tester, find.text(_long), 360);
      });
    }

    testWidgets('a tap on the tick opens its sheet, not the conversation', (
      tester,
    ) async {
      final r = rig(brand: true);
      await r.pump(tester);
      await r.type(tester, 'needle');
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(r.openedConversations, isEmpty);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(header('Peer c1'));
      await tester.pumpAndSettle();
      expect(r.openedConversations, ['c1']);
    });
  });
}
