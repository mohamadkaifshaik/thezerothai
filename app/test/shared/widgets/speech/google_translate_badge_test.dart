import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/speech/google_translate_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    required Color text,
    Brightness theme = Brightness.light,
    double scale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(brightness: theme),
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: child!,
      ),
      home: Scaffold(
        body: Center(child: GoogleTranslateBadge(textColor: text)),
      ),
    ),
  );
  String picture(WidgetTester tester) =>
      ((tester.widget<Image>(find.byType(Image)).image) as AssetImage)
          .assetName;
  final patch = find.byKey(GoogleTranslateBadge.patchKey);

  testWidgets('light on a dark ground, in colour on a light one', (
    tester,
  ) async {
    await show(tester, text: Colors.white);
    expect(picture(tester), endsWith('/white.png'));
    await show(tester, text: Colors.black);
    expect(picture(tester), endsWith('/color.png'));
    expect(patch, findsNothing);
  });

  testWidgets('on a coloured bubble of the dark theme it gets a white ground: '
      'its colours may not change', (tester) async {
    await show(tester, text: Colors.black, theme: Brightness.dark);
    expect(picture(tester), endsWith('/color.png'));
    expect(patch, findsOneWidget);
    await show(tester, text: Colors.white, theme: Brightness.dark);
    expect(patch, findsNothing);
  });

  testWidgets('it grows with the text, in its own shape', (tester) async {
    await show(tester, text: Colors.black, scale: 2);
    final size = tester.getSize(find.byType(Image));
    expect(size, const Size(183, 24));
    expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
    expect(tester.widget<Image>(find.byType(Image)).color, isNull);
  });

  testWidgets('it is read aloud', (tester) async {
    await show(tester, text: Colors.black);
    expect(find.bySemanticsLabel('Translated by Google'), findsOneWidget);
  });
}
