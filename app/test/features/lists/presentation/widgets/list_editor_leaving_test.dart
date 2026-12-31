import 'dart:async';

import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/presentation/widgets/list_editor_sheet.dart';
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/theme_harness.dart';

class _MockLists extends Mock implements ListsRepository {}

/// Leaving the list editor: a page on a phone, a dialog on a tablet.
void main() {
  late _MockLists lists;

  setUpAll(() => registerFallbackValue(pb.ListTopic.LIST_TOPIC_UNSPECIFIED));
  setUp(() => lists = _MockLists());

  Future<void> open(WidgetTester tester, {required Size size}) async {
    await pumpThemed(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showListEditor(context, repository: lists),
          child: const Text('below'),
        ),
      ),
      size: size,
    );
    await tester.tap(find.text('below'));
    await tester.pumpAndSettle();
  }

  final name = find.byKey(const ValueKey('field-Name'));

  testWidgets('nothing written: Close leaves at once', (tester) async {
    await open(tester, size: const Size(360, 800));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(ListEditorSheet), findsNothing);
  });

  for (final (how, size) in const [
    ('Back on a phone', Size(360, 800)),
    ('a tap beside the dialog', Size(1024, 900)),
  ]) {
    testWidgets('$how asks before dropping what was written', (tester) async {
      await open(tester, size: size);
      await tester.enterText(name, 'Friends');
      await tester.pump();
      if (size.width < 600) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tapAt(const Offset(8, 8));
      }
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);

      await tester.tap(find.widgetWithText(AppPillButton, 'Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Friends'), findsOneWidget);
    });
  }

  testWidgets('Back does not leave while the list is being saved', (
    tester,
  ) async {
    final answer = Completer<pb.ListInfo>();
    when(
      () => lists.createList(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        isPrivate: any(named: 'isPrivate'),
        topic: any(named: 'topic'),
      ),
    ).thenAnswer((_) => answer.future);
    await open(tester, size: const Size(360, 800));
    await tester.enterText(name, 'Friends');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppPillButton, 'Save'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    // The page going away takes a few frames; the spinner never settles.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(ListEditorSheet), findsOneWidget);

    answer.complete(pb.ListInfo(listId: '7', name: 'Friends'));
    await tester.pumpAndSettle();
    expect(find.byType(ListEditorSheet), findsNothing);
  });
}
