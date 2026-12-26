import 'package:dzeroth/features/lists/presentation/widgets/list_row_skeleton.dart';
import 'package:dzeroth/shared/widgets/primitives/feedback/app_skeleton.dart';
import 'package:dzeroth/shared/widgets/user/user_list_skeleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/theme_harness.dart';

void main() {
  testWidgets('List rows load with a rounded tile, not an avatar circle', (
    tester,
  ) async {
    await pumpThemed(tester, const ListRowSkeleton(rows: 3));

    final rows = tester.widgetList<AppSkeletonRow>(find.byType(AppSkeletonRow));
    expect(rows, hasLength(3));
    for (final r in rows) {
      expect(r.leadingRadius, isNotNull);
    }
    final leading = tester
        .widgetList<AppSkeletonBlock>(find.byType(AppSkeletonBlock))
        .where((b) => b.width != null);
    expect(leading.every((b) => !b.circle), isTrue);
    expect(find.bySemanticsLabel('Loading lists'), findsOneWidget);
  });

  testWidgets('a window too short for the rows clips them', (tester) async {
    await pumpThemed(
      tester,
      const Column(children: [Expanded(child: ListRowSkeleton())]),
      size: const Size(844, 200),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('people load the same way', (tester) async {
    await pumpThemed(
      tester,
      const Column(children: [Expanded(child: UserListSkeleton())]),
      size: const Size(844, 200),
    );
    expect(tester.takeException(), isNull);
  });
}
