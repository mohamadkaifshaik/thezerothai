import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/shell_shortcuts.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/keyboard_feed_rows.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Batch 5 (desktop power keys): `l`, `r` and `b` on the selected feed row
/// run that row's own action bar callbacks, under the shell's keyboard, at
/// every width band.
void main() {
  const count = 6;
  const viewports = <String, Size>{
    '360x800': Size(360, 800),
    '390x844': Size(390, 844),
    '768x1024': Size(768, 1024),
    '1024x768': Size(1024, 768),
    '1440x900': Size(1440, 900),
  };

  late FeedKeyboardRows rows;
  late List<String> calls;

  setUp(() {
    rows = FeedKeyboardRows();
    calls = [];
  });

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    bool bookmarks = true,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: ShellShortcuts(
            goShortcuts: const [],
            child: ListView.builder(
              itemCount: count,
              itemBuilder: (context, index) => KeyboardFeedRow(
                key: ValueKey('row-$index'),
                rows: rows,
                index: index,
                onOpen: () => calls.add('open $index'),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('post $index'),
                      PostActionBar(
                        actions: PostActions(
                          onLike: () => calls.add('like $index'),
                          onReply: () => calls.add('reply $index'),
                          onBookmark: bookmarks
                              ? () => calls.add('bookmark $index')
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// What `j` does [steps] times (the feed view answers the shell's signal
  /// with exactly this call).
  Future<void> select(WidgetTester tester, int steps) async {
    for (var i = 0; i < steps; i++) {
      rows.move(
        1,
        itemCount: count,
        selectable: (_) => true,
        reduceMotion: true,
      );
      await tester.pumpAndSettle();
    }
  }

  for (final vp in viewports.entries) {
    testWidgets('${vp.key}: l, r and b act on the selected post', (
      tester,
    ) async {
      await pump(tester, vp.value);
      await select(tester, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(calls, ['like 1', 'reply 1', 'bookmark 1', 'open 1']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no selected post: l, r and b do nothing', (tester) async {
    await pump(tester, viewports['1440x900']!);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    expect(calls, isEmpty);
  });

  testWidgets('a key whose button the post lacks does nothing', (tester) async {
    await pump(tester, viewports['1440x900']!, bookmarks: false);
    await select(tester, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    expect(calls, ['like 0']);
  });

  testWidgets('Ctrl, Cmd and Alt chords are left to the system', (
    tester,
  ) async {
    await pump(tester, viewports['1440x900']!);
    await select(tester, 1);
    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.altLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(modifier);
    }
    expect(calls, isEmpty);
  });

  for (final key in [
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
  ]) {
    testWidgets('${key.keyLabel} on a button of the row presses the button, '
        'not the row', (tester) async {
      await pump(tester, viewports['1440x900']!);
      for (final pressed in ['reply 0', 'like 0', 'bookmark 0']) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        calls.clear();
        await tester.sendKeyEvent(key);
        expect(calls, [pressed]);
      }
    });
  }
}
