import 'package:dzeroth/core/widgets/shell/shell_shortcuts.dart';
import 'package:dzeroth/features/messages/presentation/widgets/inbox_controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The shell's single-key shortcuts (roadmap P2-2, W8).
void main() {
  late List<String> calls;

  setUp(() => calls = []);

  Future<void> pump(
    WidgetTester tester, {
    bool newPost = true,
    bool enabled = true,
    bool searchElsewhere = true,
    Widget body = const SizedBox.expand(),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => TickerMode(enabled: enabled, child: child!),
        home: Scaffold(
          body: ShellShortcuts(
            onNewPost: newPost ? () => calls.add('new post') : null,
            onSearchElsewhere: searchElsewhere
                ? () => calls.add('search page')
                : null,
            goShortcuts: [
              ShellGoShortcut(
                key: 'h',
                label: 'Home',
                onGo: () => calls.add('go home'),
              ),
              ShellGoShortcut(
                key: 'm',
                label: 'Messages',
                onGo: () => calls.add('go messages'),
              ),
            ],
            child: body,
          ),
        ),
      ),
    );
  }

  testWidgets('hidden routes ignore global keys and forget pending chords', (
    tester,
  ) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await pump(tester, enabled: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    expect(calls, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    expect(calls, ['new post']);
  });

  testWidgets('n opens a new post', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    expect(calls, ['new post']);
  });

  testWidgets('n does nothing without posting', (tester) async {
    await pump(tester, newPost: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    expect(calls, isEmpty);
  });

  testWidgets('g then a letter goes to that page', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(calls, ['go messages']);
    // The letter alone goes nowhere.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    expect(calls, ['go messages']);
  });

  testWidgets('g waits for the second key only so long', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump(kShellGoTimeout + const Duration(milliseconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(calls, isEmpty);
  });

  testWidgets('a field with the focus keeps its keys', (tester) async {
    await pump(tester, body: const Center(child: TextField()));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.pump();
    expect(calls, isEmpty);
  });

  testWidgets('Ctrl, Cmd and Alt chords are not shortcuts', (tester) async {
    await pump(tester);
    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.altLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.sendKeyUpEvent(modifier);
    }
    expect(calls, isEmpty);
  });

  testWidgets('? lists the shortcuts, and keys wait while it is open', (
    tester,
  ) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.text(kKeyboardShortcutsTitle), findsOneWidget);
    expect(find.text('New post'), findsOneWidget);
    expect(find.text('Go to Messages'), findsOneWidget);
    expect(find.text('g then m'), findsOneWidget);
    expect(find.text('Like the selected post'), findsOneWidget);
    expect(find.text('Reply to the selected post'), findsOneWidget);
    expect(find.text('Bookmark the selected post'), findsOneWidget);
    expect(find.text('Back to top, or show new posts'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    expect(calls, isEmpty);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text(kKeyboardShortcutsTitle), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    expect(calls, ['new post']);
  });

  testWidgets('/ focuses the search field on screen', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await pump(
      tester,
      body: Center(
        child: SizedBox(
          width: 200,
          child: ShellSearchTarget(child: TextField(focusNode: node)),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    expect(node.hasFocus, isTrue);
    expect(calls, isEmpty);
  });

  testWidgets('/ focuses the inbox search field', (tester) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    await pump(
      tester,
      body: InboxControls(
        controller: text,
        filter: InboxFilter.all,
        onQueryChanged: (_) {},
        onFilterChanged: (_) {},
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);
    expect(calls, isEmpty);
  });

  testWidgets('/ with no search field on screen goes to the search page', (
    tester,
  ) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    expect(calls, ['search page']);
  });

  testWidgets('j and k go to the first feed that claims them', (tester) async {
    final steps = <int>[];
    await pump(tester, body: _FeedProbe(onStep: steps.add, claims: true));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    expect(steps, [1, -1]);
  });

  testWidgets('. asks the feed on screen for its top', (tester) async {
    final tops = <String>[];
    await pump(tester, body: _TopProbe(onTop: () => tops.add('top')));
    await tester.sendKeyEvent(LogicalKeyboardKey.period, character: '.');
    expect(tops, ['top']);
  });

  testWidgets('. with Ctrl held is not a shortcut', (tester) async {
    final tops = <String>[];
    await pump(tester, body: _TopProbe(onTop: () => tops.add('top')));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.period, character: '.');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(tops, isEmpty);
  });
}

class _TopProbe extends StatefulWidget {
  const _TopProbe({required this.onTop});

  final VoidCallback onTop;

  @override
  State<_TopProbe> createState() => _TopProbeState();
}

class _TopProbeState extends State<_TopProbe> {
  ShellKeyboardSignal? _signal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _signal?.removeListener(_answer);
    _signal = ShellKeyboardScope.maybeOf(context)?.top?..addListener(_answer);
  }

  void _answer() {
    widget.onTop();
    _signal!.claim();
  }

  @override
  void dispose() {
    _signal?.removeListener(_answer);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _FeedProbe extends StatefulWidget {
  const _FeedProbe({required this.onStep, required this.claims});

  final ValueChanged<int> onStep;
  final bool claims;

  @override
  State<_FeedProbe> createState() => _FeedProbeState();
}

class _FeedProbeState extends State<_FeedProbe> {
  ShellFeedSignal? _signal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _signal?.removeListener(_answer);
    _signal = ShellKeyboardScope.maybeOf(context)?.feed?..addListener(_answer);
  }

  void _answer() {
    widget.onStep(_signal!.step);
    if (widget.claims) _signal!.claim();
  }

  @override
  void dispose() {
    _signal?.removeListener(_answer);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
