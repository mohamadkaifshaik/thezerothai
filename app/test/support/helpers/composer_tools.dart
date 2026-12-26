import 'package:dzeroth/core/icons/dz_icon_data.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_pill.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_tool_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'package:flutter_test/flutter_test.dart';

/// A composer's tool, by its glyph.
Finder composerTool(DzIconData icon) => find.byWidgetPredicate(
  (w) => w is ComposerToolButton && identical(w.icon, icon),
);

/// The one tool for photos, a video and a GIF.
final Finder mediaTool = composerTool(DzIcons.image);

/// A pill above a post's words, by its glyph.
Finder composerPill(DzIconData icon) =>
    find.byWidgetPredicate((w) => w is ComposerPill && identical(w.icon, icon));

bool toolIsOn(WidgetTester tester, Finder tool) =>
    tester.widget<ComposerToolButton>(tool).onPressed != null;

String toolTooltip(WidgetTester tester, Finder tool) =>
    tester.widget<ComposerToolButton>(tool).tooltip;

/// A row of the menu the [mediaTool] opens.
Finder mediaMenuRow(String label) => find.widgetWithText(AppMenuItemRow, label);

/// Opens the [mediaTool]'s menu and leaves it open.
Future<void> openMediaMenu(WidgetTester tester) async {
  await tester.ensureVisible(mediaTool);
  await tester.tap(mediaTool);
  await tester.pumpAndSettle();
}

/// Adds [what] ("Photos", "Video", "GIF") through the [mediaTool].
Future<void> addMedia(WidgetTester tester, String what) async {
  await openMediaMenu(tester);
  // With only photos to add the tool opens the picker itself.
  final row = mediaMenuRow(what);
  if (row.evaluate().isEmpty) return;
  await tester.tap(row);
  await tester.pumpAndSettle();
}
