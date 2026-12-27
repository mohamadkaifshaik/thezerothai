import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/presentation/bloc/list_editor_cubit.dart';
import 'package:dzeroth/features/lists/presentation/widgets/list_editor_sheet.dart';
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/theme_harness.dart';

class _MockLists extends Mock implements ListsRepository {}

void main() {
  late _MockLists repo;

  setUp(() => repo = _MockLists());

  Future<void> open(WidgetTester tester, pb.ListInfo? existing) => pumpThemed(
    tester,
    Navigator(
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => BlocProvider(
          create: (_) => ListEditorCubit(repository: repo, existing: existing),
          child: const Material(child: ListEditorSheet()),
        ),
      ),
    ),
  );

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pump();
  }

  testWidgets('a new list is saved with the topic chosen', (tester) async {
    when(
      () => repo.createList(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: 'Street food',
        isPrivate: true,
        topic: pb.ListTopic.LIST_TOPIC_FOOD,
      ),
    ).thenAnswer((_) async => pb.ListInfo(listId: '1'));
    await open(tester, null);
    await tester.enterText(
      find.byKey(const ValueKey('field-Name')),
      'Street food',
    );
    await tap(tester, 'City');
    await tap(tester, 'Food');
    await tap(tester, 'Save');
    verify(
      () => repo.createList(
        idempotencyKey: any(named: 'idempotencyKey'),
        name: 'Street food',
        isPrivate: true,
        topic: pb.ListTopic.LIST_TOPIC_FOOD,
      ),
    ).called(1);
  });

  testWidgets('pressing the topic again takes it away, and only that is sent', (
    tester,
  ) async {
    when(
      () => repo.updateList(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '1',
        topic: pb.ListTopic.LIST_TOPIC_UNSPECIFIED,
      ),
    ).thenAnswer((_) async => pb.ListInfo(listId: '1'));
    await open(
      tester,
      pb.ListInfo(
        listId: '1',
        name: 'Street food',
        topic: pb.ListTopic.LIST_TOPIC_FOOD,
      ),
    );
    await tap(tester, 'Food');
    await tap(tester, 'Save');
    verify(
      () => repo.updateList(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '1',
        topic: pb.ListTopic.LIST_TOPIC_UNSPECIFIED,
      ),
    ).called(1);
  });
}
