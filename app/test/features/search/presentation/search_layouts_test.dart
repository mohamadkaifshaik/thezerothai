import 'package:dzeroth/features/location/domain/location_feature_flag.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart' show RepositoryProvider;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/rigs/context_pane_rig.dart';
import '../../../support/fakes/fake_explore_feed_repository.dart';

// Explore from the dzeroth-mobile, tablet and desktop mocks: on the For you
// tab ranked trend rows with a chevron and People to follow, Settings next to
// the search field. From 1200 dp the shell's side column ("You might like")
// sits beside the page too.

const _screenshots = bool.fromEnvironment('EXPLORE_PEOPLE_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/explore-people/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet band A': Size(744, 1133),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

Future<ContextPaneRig> _open(
  WidgetTester tester,
  Size size, {
  double textScale = 1,
  Brightness brightness = Brightness.light,
  Set<String> flags = kContextPaneFlags,
}) async {
  final rig = ContextPaneRig();
  await rig.pump(
    tester,
    location: '/explore',
    width: size.width,
    height: size.height,
    textScale: textScale,
    brightness: brightness,
    flags: flags,
    wrap: (app) => RepositoryProvider<ExploreFeedRepository>.value(
      value: FakeExploreFeedRepository(),
      child: app,
    ),
    page: (path) => path == '/explore'
        ? const ExploreScreen(initialTab: ExploreTab.forYou)
        : Text('$path body'),
  );
  return rig;
}

/// The header's gear: the phone header (`ExplorePhoneHeader`) names it
/// "Explore settings", the wider top bar "Settings".
String _gear(Size size) =>
    size.width < AppBreakpoints.mobile ? 'Explore settings' : 'Settings';

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    final desktop = size.width >= 1200;
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('ranked trends, People to follow below them (inline only '
          'below desktop), one call each', (tester) async {
        final rig = await _open(tester, size);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
        expect(find.text('5'), findsNothing, reason: 'the top four only');
        expect(rig.trendCalls, 1);
        final side = find.descendant(
          of: find.byType(AppSideColumn),
          matching: find.text('You might like'),
        );
        if (desktop) {
          // From 1200 dp the shell's side column carries the suggestions, so
          // the page does not repeat them (one card, one place, one call).
          expect(find.text('People to follow'), findsNothing);
          expect(side, findsOneWidget);
        } else {
          expect(side, findsNothing);
          expect(
            tester.getTopLeft(find.text('People to follow')).dy,
            greaterThan(tester.getTopLeft(find.text('Trending')).dy),
          );
        }
        expect(rig.suggestionCalls, 1);
      });

      testWidgets('Settings opens from the header', (tester) async {
        final rig = await _open(tester, size);
        await tester.tap(find.byTooltip(_gear(size)).first);
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/settings');
      });

      testWidgets('F8: with location on the gear opens Explore settings', (
        tester,
      ) async {
        final rig = await _open(
          tester,
          size,
          flags: {...kContextPaneFlags, kFeatureLocation},
        );
        await tester.tap(find.byTooltip(_gear(size)).first);
        await tester.pumpAndSettle();
        expect(rig.router.state.uri.path, '/explore/settings');
      });
    });
  }

  testWidgets('phone at text scale 2.0: nothing overflows', (tester) async {
    await _open(tester, _sizes['phone']!, textScale: 2);
    expect(tester.takeException(), isNull);
  });

  group('screenshots', () {
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: name, value: size) in _sizes.entries) {
        testWidgets('explore $name ${brightness.name}', (tester) async {
          await _open(tester, size, brightness: brightness);
          await _capture(tester, 'explore-$name-${brightness.name}');
        }, skip: !_screenshots);
      }
    }
  });
}
