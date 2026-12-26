import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the menu of a group's info; nothing where it has none.
Future<void> openGroupMenu(WidgetTester tester) async {
  final menu = find.byKey(GroupInfoScreen.menuKey);
  if (menu.evaluate().isEmpty) return;
  await tester.tap(menu);
  await tester.pumpAndSettle();
}
