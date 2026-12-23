import 'package:flutter_test/flutter_test.dart';

import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/lists_tablet_rig.dart';

// How the Lists pages look, and the question asked before a member goes.

const _list = '/lists/$kRigListId';

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    List<String> push = const [],
  }) async {
    final rig = ListsTabletRig()..server.viewerOwnsList = true;
    await rig.pump(
      tester,
      push: push,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
  }

  pictureScreen('lists', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen('list', (tester, look) => open(tester, look, push: [_list]));
  // Opened from the List, as in the app: that is how the page knows the owner.
  pictureScreen(
    'list_members',
    (tester, look) => open(tester, look, push: [_list, '$_list/members']),
  );
  pictureScreen('list_member_remove', (tester, look) async {
    await open(tester, look, push: [_list, '$_list/members']);
    await tester.tap(find.text('Remove').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Remove @'), findsOneWidget);
  }, looks: kOverlayLooks);
}
