import 'package:dzeroth/features/lists/presentation/bloc/list_detail_state.dart';
import 'package:dzeroth/features/lists/presentation/widgets/list_detail_header.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/geometry.dart';
import '../../../support/theme_harness.dart';
import '../../../support/verified_ticks.dart';

const _long =
    'A very long owner name that would fill the whole hero line and much more '
    'and then some more words again';

/// The verified tick after the owner's name on the wide List hero.
void main() {
  ListDetailState state({
    String name = 'Olivia',
    bool brand = false,
    bool subscriber = false,
  }) => ListDetailState(
    status: ListDetailStatus.ready,
    header: pb.ListInfo(
      listId: '77',
      name: 'Friends',
      memberCount: 3,
      owner: withTick(
        common.AuthorSnapshot(
          userId: 'owner',
          handle: 'olivia',
          displayName: name,
        ),
        brand: brand,
        subscriber: subscriber,
      ),
    ),
  );

  Future<List<int>> pumpHeader(
    WidgetTester tester,
    ListDetailState state, {
    MatrixEnv? env,
  }) async {
    final opened = <int>[];
    await pumpThemed(
      tester,
      SingleChildScrollView(
        child: ListDetailHeader(
          state: state,
          isOwner: false,
          onMembers: () {},
          onOwner: () => opened.add(1),
          onTogglePin: () {},
          onEdit: () {},
          onRetry: () {},
        ),
      ),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(800, 800),
      textScale: env?.textScale ?? 1,
    );
    return opened;
  }

  for (final (brand, subscriber, kind) in kTickCases) {
    testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpHeader(tester, state(brand: brand, subscriber: subscriber));
      expect(shownTick(tester), kind);
      if (kind != null) {
        expect(
          tester.widget<VerifiedBadge>(find.byType(VerifiedBadge)).onDark,
          isTrue,
          reason: 'the hero is dark in every theme',
        );
      }
      // The owner link speaks one label: the tick's, once, after the name.
      expect(
        find.bySemanticsLabel(
          kind == null
              ? 'List by Olivia, @olivia'
              : 'List by Olivia, ${kind.label}, @olivia',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });
  }

  forEachThemeAndWidth(
    'a long name gives way to the tick',
    (tester, env) async {
      await pumpHeader(tester, state(name: _long, subscriber: true), env: env);
      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(_long), env.size.width);
    },
    widths: const [600, 1200],
    textScales: kMatrixTextScalesLarge,
  );

  testWidgets('a tap on the tick opens its sheet, not the owner', (
    tester,
  ) async {
    final opened = await pumpHeader(tester, state(brand: true));
    await tester.tap(find.byType(VerifiedBadge));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedSheet), findsOneWidget);
    expect(opened, isEmpty);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Olivia'));
    await tester.pumpAndSettle();
    expect(opened, [1]);
  });
}
