import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/lists/presentation/widgets/list_row.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as community_pb;
import 'package:fixnum/fixnum.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_back_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/rigs/lists_tablet_rig.dart';

// Lists, ListDetail, ListMembers and UserLists from the
// dzeroth-mobile, tablet and desktop mocks: one set of actions at every
// width. A List's row is the same everywhere.

const _screenshots = bool.fromEnvironment('LISTS_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/lists/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

enum _Screen { lists, detail, members, userLists }

/// Opens [screen] as the app does (a push over the page it comes from), as
/// the owner of [kRigListId], which is also pinned to Home.
Future<ListsTabletRig> _open(
  WidgetTester tester,
  _Screen screen,
  Size size, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool owner = true,
}) async {
  final rig = ListsTabletRig();
  rig.server.viewerOwnsList = owner;
  rig.server.pinRigList();
  final listPath = AppRouter.listPath(kRigListId);
  final (location, push) = switch (screen) {
    _Screen.lists => (AppRouter.listsPath, const <String>[]),
    _Screen.detail => (AppRouter.listsPath, [listPath]),
    _Screen.members => (
      AppRouter.listsPath,
      [listPath, AppRouter.listMembersPath(kRigListId)],
    ),
    _Screen.userLists => (
      AppRouter.profilePath('olivia'),
      [AppRouter.userListsPath(kRigOwnerId)],
    ),
  };
  await rig.pump(
    tester,
    location: location,
    push: push,
    pushExtra: screen == _Screen.userLists ? 'olivia' : null,
    width: size.width,
    height: size.height,
    brightness: brightness,
    textScale: textScale,
  );
  return rig;
}

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('$name: Home tabs are pinned, moved and unpinned, and a '
        'refused change is put back', (tester) async {
      final rig = ListsTabletRig();
      rig.server.viewerOwnsList = true;
      rig.server.pinRigList();
      rig.server.joined = [
        community_pb.Community(
          communityId: 'community-1',
          name: 'Builders',
          memberCount: Int64(1200),
        ),
      ];
      await rig.pump(
        tester,
        width: size.width,
        height: size.height,
        extraFlags: {'communities'},
      );
      Iterable<String> tabs() => rig.server.tabs.tabs.map((tab) => tab.id);

      // Only what is not a tab yet is offered.
      await tester.tap(find.byTooltip('Pin to Home'));
      await tester.pumpAndSettle();
      final sheet = find.ancestor(
        of: find.text('Community, 1.2K members'),
        matching: find.byType(ListView),
      );
      expect(
        find.descendant(of: sheet, matching: find.text('Books')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('Friends')),
        findsNothing,
      );
      await tester.tap(find.text('Builders'));
      await tester.pumpAndSettle();
      expect(tabs(), [kRigListId, 'community-1']);
      expect(rig.server.count('SetHomeTabs'), 1);

      // Without dragging: the handle's menu.
      await tester.tap(find.byTooltip('Move Builders'));
      await tester.pumpAndSettle();
      expect(find.text('Move down'), findsNothing);
      await tester.tap(find.text('Move up'));
      await tester.pumpAndSettle();
      expect(tabs(), ['community-1', kRigListId]);
      expect(rig.server.count('SetHomeTabs'), 2);

      final destination = tester.getCenter(find.byTooltip('Move Builders'));
      final drag = await tester.startGesture(
        tester.getCenter(find.byTooltip('Move Friends')),
      );
      await drag.moveBy(const Offset(0, -24));
      await tester.pump();
      await drag.moveTo(destination);
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(tabs(), [kRigListId, 'community-1']);
      expect(rig.server.count('SetHomeTabs'), 3);

      rig.server.failNextHomeTabsWrite = true;
      await tester.tap(find.byTooltip('Unpin Builders'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Unpin Builders'), findsOneWidget);
      expect(
        find.text('No connection. Check your network and try again.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Unpin Builders'));
      await tester.pumpAndSettle();
      expect(tabs(), [kRigListId]);
      // One tab has nowhere to go.
      expect(find.byTooltip('Move Friends'), findsNothing);
    });
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    final phone = size.width < 600;

    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('Lists: the look', (tester) async {
        await _open(tester, _Screen.lists, size);
        final card = find.byKey(const ValueKey('home-tabs'));
        expect(card, findsOneWidget);
        expect(find.text('Always first'), findsOneWidget);
        // The tabs stand beside the Lists where there is a side column.
        expect(inListsPage(card), phone ? findsOneWidget : findsNothing);
        expect(find.text('Your Lists'), findsOneWidget);
        // Friends is a tab and one of the Lists.
        expect(find.text('Friends'), findsNWidgets(2));
        expect(inListsPage(find.text('Books')), findsOneWidget);
        expect(find.text('3 people, public'), findsOneWidget);
        expect(
          tester.getSize(
            inListsPage(
              find.descendant(
                of: find.byType(ListRow),
                matching: find.byType(AppScene),
              ),
            ).first,
          ),
          const Size.square(56),
        );
        expect(find.byTooltip('Back'), phone ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Lists: Create, the options of a List and a row', (
        tester,
      ) async {
        var rig = await _open(tester, _Screen.lists, size);
        await tester.tap(find.byTooltip('Create a new List'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);

        rig = await _open(tester, _Screen.lists, size);
        await tester.tap(find.byTooltip('Options for Books'));
        await tester.pumpAndSettle();
        expect(find.text('People on this List'), findsOneWidget);
        await tester.tap(find.text('Pin to Home'));
        await tester.pumpAndSettle();
        expect(rig.server.tabs.tabs.map((tab) => tab.id), [kRigListId, '78']);
        await tester.tap(find.byTooltip('Options for Books'));
        await tester.pumpAndSettle();
        expect(find.text('Unpin from Home'), findsOneWidget);
        await tester.tap(find.text('Edit List'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);

        rig = await _open(tester, _Screen.lists, size);
        await tester.tap(find.text('Books'));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.listPath('78'));
      });

      testWidgets('ListDetail: the look', (tester) async {
        await _open(tester, _Screen.detail, size);
        expect(find.byKey(const ValueKey('list-hero')), findsOneWidget);
        expect(
          find.text(
            phone
                ? 'People I like to read By @alice · Public'
                : 'LIST · PUBLIC',
          ),
          findsOneWidget,
        );
        expect(find.text('Friends', findRichText: true), findsOneWidget);
        expect(find.text('3 Members', findRichText: true), findsOneWidget);
        // A phone holds Back in the hero; the wide mocks have a top bar.
        expect(
          find.byType(AppBackHeader),
          phone ? findsNothing : findsOneWidget,
        );
        expect(find.byTooltip('Back'), findsOneWidget);
        final hero = tester.getRect(find.byKey(const ValueKey('list-hero')));
        // Edge to edge on a phone; the wide hero sits in the column.
        expect(hero.width, phone ? size.width : lessThan(size.width));
        expect(tester.takeException(), isNull);
      });

      testWidgets('ListDetail: Back, Pin, Members, Edit List and Report', (
        tester,
      ) async {
        var rig = await _open(tester, _Screen.detail, size);
        await tester.tap(
          find.text(phone ? 'Pinned to Home' : 'Unpin from Home'),
        );
        await tester.pumpAndSettle();
        expect(rig.server.count('SetHomeTabs'), 1);

        rig = await _open(tester, _Screen.detail, size);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.listsPath);

        rig = await _open(tester, _Screen.detail, size);
        await tester.tap(find.text('3 Members', findRichText: true));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.listMembersPath(kRigListId));

        rig = await _open(tester, _Screen.detail, size);
        await tester.tap(find.text('Edit List'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);

        await _open(tester, _Screen.detail, size, owner: false);
        expect(find.text('Edit List'), findsNothing);
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        expect(find.text('Report List'), findsOneWidget);
      });

      testWidgets('ListMembers: the look and Remove', (tester) async {
        final rig = await _open(tester, _Screen.members, size);
        expect(find.text('Members'), findsOneWidget);
        expect(find.text('Friends'), findsOneWidget);
        expect(find.text('Members · 3'), findsOneWidget);
        expect(find.text('Suggested'), findsNothing);
        expect(find.text('Remove'), findsNWidgets(3));
        await tester.tap(find.text('Remove').first);
        await tester.pumpAndSettle();
        expect(find.text('Remove @mia?'), findsOneWidget);
        await tester.tap(find.widgetWithText(AppPillButton, 'Remove').last);
        await tester.pumpAndSettle();
        expect(rig.server.count('RemoveListMember'), 1);
        expect(find.text('Members · 2'), findsOneWidget);
      });

      testWidgets('UserLists: the look and a row', (tester) async {
        final rig = await _open(tester, _Screen.userLists, size);
        expect(find.text("Olivia Owner's lists"), findsOneWidget);
        expect(find.text('2 public lists'), findsOneWidget);
        expect(find.text('Chess'), findsOneWidget);
        expect(find.text('Runners'), findsOneWidget);
        expect(find.text('2 people'), findsNWidgets(2));
        await tester.tap(find.text('Chess'));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.listPath('79'));
      });
    });
  }

  group('text scale 2.0 on a phone: nothing overflows', () {
    for (final screen in _Screen.values) {
      testWidgets(screen.name, (tester) async {
        await _open(tester, screen, _sizes['phone']!, textScale: 2);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('screenshots', () {
    for (final screen in _Screen.values) {
      for (final brightness in Brightness.values) {
        for (final MapEntry(key: name, value: size) in _sizes.entries) {
          testWidgets('${screen.name} $name ${brightness.name}', (
            tester,
          ) async {
            await _open(tester, screen, size, brightness: brightness);
            await _capture(tester, '${screen.name}-$name-${brightness.name}');
          }, skip: !_screenshots);
        }
      }
    }
  });
}
