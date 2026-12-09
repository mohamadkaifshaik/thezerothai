import 'package:dzeroth/features/lists/presentation/bloc/list_detail_state.dart';
import 'package:dzeroth/features/lists/presentation/widgets/list_detail_header.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/helpers/verified_ticks.dart';

const _long =
    'A very long owner name that would fill the whole hero line and much more '
    'and then some more words again';

/// The verified tick after the owner's name on the wide List hero, and
/// after the owner's @handle on the phone hero.
void main() {
  ListDetailState state({
    String name = 'Olivia',
    String description = '',
    bool brand = false,
    bool subscriber = false,
  }) => ListDetailState(
    status: ListDetailStatus.ready,
    header: pb.ListInfo(
      listId: '77',
      name: 'Friends',
      description: description,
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

  group('phone hero', () {
    const phone = Size(390, 800);
    // The owner line: "By @handle · Public", the tick right after @handle.
    final ownerLine = find.textContaining('By @olivia', findRichText: true);

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpHeader(
          tester,
          state(brand: brand, subscriber: subscriber),
          env: const MatrixEnv(
            brightness: Brightness.light,
            size: phone,
            textScale: 1,
          ),
        );
        expect(shownTick(tester), kind);
        if (kind != null) {
          expect(
            find.descendant(
              of: ownerLine,
              matching: find.byType(VerifiedBadge),
            ),
            findsOneWidget,
            reason: 'inside the owner line',
          );
          expect(
            tester.widget<VerifiedBadge>(find.byType(VerifiedBadge)).onDark,
            isTrue,
            reason: 'the hero is navy in every theme',
          );
        }
        // The owner link speaks one label: the tick's, once, after @handle.
        expect(
          find.bySemanticsLabel(
            kind == null
                ? 'By @olivia · Public'
                : 'By @olivia, ${kind.label} · Public',
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    testWidgets('with a description the label keeps it first', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpHeader(
        tester,
        state(description: 'People I trust', subscriber: true),
        env: const MatrixEnv(
          brightness: Brightness.light,
          size: phone,
          textScale: 1,
        ),
      );
      expect(
        find.bySemanticsLabel(
          'People I trust By @olivia, Verified subscriber · Public',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('the tick sits right after @handle, before the visibility', (
      tester,
    ) async {
      await pumpHeader(
        tester,
        state(brand: true),
        env: const MatrixEnv(
          brightness: Brightness.light,
          size: phone,
          textScale: 1,
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(ownerLine);
      final text = paragraph.text.toPlainText();
      final handleEnd = text.indexOf('@olivia') + '@olivia'.length;
      // The handle's last glyph ends where the tick starts.
      final handleBox = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: handleEnd - 1, extentOffset: handleEnd),
          )
          .single;
      final visibilityBox = paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: text.indexOf('Public'),
              extentOffset: text.indexOf('Public') + 1,
            ),
          )
          .single;
      final origin = paragraph.localToGlobal(Offset.zero);
      final tick = tester.getRect(find.byType(VerifiedBadge));
      expect(tick.left, greaterThanOrEqualTo(origin.dx + handleBox.right));
      expect(tick.right, lessThanOrEqualTo(origin.dx + visibilityBox.left));
    });

    forEachThemeAndWidth(
      'a long description and the tick fit',
      (tester, env) async {
        await pumpHeader(
          tester,
          state(
            description: List.filled(12, 'Long description words').join(' '),
            subscriber: true,
          ),
          env: env,
        );
        expectNoOverflow(tester);
        expect(shownTick(tester), VerifiedKind.person);
      },
      widths: const [320, 390],
      textScales: kMatrixTextScalesLarge,
    );

    testWidgets('a tap on the tick opens its sheet, not the owner', (
      tester,
    ) async {
      final opened = await pumpHeader(
        tester,
        state(subscriber: true),
        env: const MatrixEnv(
          brightness: Brightness.light,
          size: phone,
          textScale: 1,
        ),
      );
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(opened, isEmpty);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      // "By", clear of the tick in the middle of the line.
      await tester.tapAt(
        tester.getRect(ownerLine).centerLeft + const Offset(8, 0),
      );
      await tester.pumpAndSettle();
      expect(opened, [1]);
    });
  });
}
