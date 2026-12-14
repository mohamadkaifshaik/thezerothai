import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/tablet_modal.dart';
import 'package:dzeroth/features/posts/domain/post_text_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Batch 1 rendering performance regressions', () {
    test('H-8: appLightTheme, appDarkTheme, and appViewerTheme are cached', () {
      expect(identical(appLightTheme, appLightTheme), isTrue);
      expect(identical(appDarkTheme, appDarkTheme), isTrue);
      expect(identical(appViewerTheme, appViewerTheme), isTrue);
    });

    testWidgets(
      'H-7: TabletRouteSnackBars does not invalidate Theme.of on resize',
      (tester) async {
        var themeDepsChanged = 0;
        final widthNotifier = ValueNotifier<double>(800);
        addTearDown(widthNotifier.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: appLightTheme,
            home: ValueListenableBuilder<double>(
              valueListenable: widthNotifier,
              builder: (context, width, child) => MediaQuery(
                data: MediaQueryData(size: Size(width, 800)),
                child: TabletRouteSnackBars(child: child!),
              ),
              child: _ThemeDependencyProbe(
                onChanged: () => themeDepsChanged++,
              ),
            ),
          ),
        );

        expect(themeDepsChanged, 1);

        widthNotifier.value = 950;
        await tester.pump();
        expect(themeDepsChanged, 1);

        widthNotifier.value = 1280;
        await tester.pump();
        expect(themeDepsChanged, 1);
      },
    );

    test('H-5: analyzePostLinks detects link-only text and memoizes', () {
      const onlyUrl = '  https://example.com/path  ';
      final first = analyzePostLinks(onlyUrl);
      final second = analyzePostLinks(onlyUrl);
      expect(first.links, [Uri.parse('https://example.com/path')]);
      expect(first.linkOnly, isTrue);
      expect(identical(first.links, second.links), isTrue);

      final withText = analyzePostLinks('Check https://example.com out');
      expect(withText.links, [Uri.parse('https://example.com')]);
      expect(withText.linkOnly, isFalse);
    });
  });
}

class _ThemeDependencyProbe extends StatefulWidget {
  const _ThemeDependencyProbe({required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<_ThemeDependencyProbe> createState() => _ThemeDependencyProbeState();
}

class _ThemeDependencyProbeState extends State<_ThemeDependencyProbe> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Theme.of(context);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
