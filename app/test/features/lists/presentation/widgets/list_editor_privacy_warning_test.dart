import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/presentation/bloc/list_editor_cubit.dart';
import 'package:dzeroth/features/lists/presentation/widgets/list_editor_sheet.dart';
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/rigs/theme_harness.dart';

class _MockLists extends Mock implements ListsRepository {}

/// Making a public List private removes its followers for good (the server
/// revokes them), so the editor says so before Save.
void main() {
  Future<void> open(WidgetTester tester, pb.ListInfo? existing) => pumpThemed(
    tester,
    BlocProvider(
      create: (_) =>
          ListEditorCubit(repository: _MockLists(), existing: existing),
      child: const ListEditorSheet(),
    ),
  );

  const warning = 'followers are removed';

  testWidgets('a public List switched to private warns about followers', (
    tester,
  ) async {
    await open(tester, pb.ListInfo(listId: 'l1', name: 'A', isPrivate: false));
    expect(find.textContaining(warning), findsNothing);
    expect(find.text('Anyone can see this List and who is in it.'), findsOne);

    await tester.tap(find.byType(SettingsSwitch));
    await tester.pump();

    expect(find.textContaining(warning), findsOneWidget);

    await tester.tap(find.byType(SettingsSwitch));
    await tester.pump();
    expect(find.textContaining(warning), findsNothing);
  });

  testWidgets('an already private List and a new List do not warn', (
    tester,
  ) async {
    await open(tester, pb.ListInfo(listId: 'l1', name: 'A', isPrivate: true));
    expect(find.text('Only you can see this List.'), findsOneWidget);
    expect(find.textContaining(warning), findsNothing);

    await open(tester, null);
    expect(find.text('Only you can see this List.'), findsOneWidget);
    expect(find.textContaining(warning), findsNothing);
  });
}
