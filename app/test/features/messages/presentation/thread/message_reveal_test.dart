import 'dart:async';

import 'package:dzeroth/features/messages/presentation/thread/message_reveal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The jump both thread screens use (messages plan P1.1b), on a lazy, reversed
// list of rows '0' (the newest) and up.

void main() {
  late ScrollController scroll;
  late MessageReveal jump;
  late int loaded;
  late int pagesAsked;

  setUp(() {
    scroll = ScrollController();
    jump = MessageReveal(
      scroll: scroll,
      tint: const Duration(seconds: 2),
      travel: Duration.zero,
    );
    loaded = 100;
    pagesAsked = 0;
  });
  tearDown(() => scroll.dispose());

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: ListenableBuilder(
        listenable: jump,
        builder: (context, _) => ListView.builder(
          controller: scroll,
          reverse: true,
          itemCount: loaded,
          itemBuilder: (context, i) => SizedBox(
            key: jump.tinted == '$i' ? jump.targetKey : null,
            height: 60,
            child: Text('$i'),
          ),
        ),
      ),
    ),
  );

  /// Frames as a phone draws them: the tint must not end on the way.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<RevealResult> to(
    int row, {
    int last = 1000,
    int pages = 5,
    Completer<void>? hold,
  }) => jump.to(
    '$row',
    held: () => row < loaded,
    more: () => loaded < last,
    loadOlder: () async {
      pagesAsked++;
      if (hold != null) await hold.future;
      loaded += 100;
    },
    pages: pages,
  );

  testWidgets('one that is held: in the middle, tinted, then not', (
    tester,
  ) async {
    await pump(tester);
    RevealResult? result;
    unawaited(to(80).then((r) => result = r));
    await frames(tester);
    expect(result, RevealResult.shown);
    expect(pagesAsked, 0);
    expect(jump.tinted, '80');
    expect(tester.getCenter(find.text('80')).dy, closeTo(300, 40));
    await tester.pump(const Duration(seconds: 2));
    expect(jump.tinted, isNull);
    jump.dispose();
  });

  testWidgets('one further up is paged to; past the allowed pages, or past the '
      'end, it is not reached and nothing moves', (tester) async {
    await pump(tester);
    expect(await to(950, pages: 3), RevealResult.notReached);
    expect(pagesAsked, 3);
    expect(await to(5000, last: 500), RevealResult.notReached);
    expect(loaded, 500);
    expect(jump.tinted, isNull);
    expect(scroll.offset, 0);

    loaded = 100;
    RevealResult? result;
    unawaited(to(350).then((r) => result = r));
    await frames(tester);
    expect(result, RevealResult.shown);
    expect(find.text('350'), findsOneWidget);
    jump.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the tint waits for a slow way there', (tester) async {
    await pump(tester);
    RevealResult? result;
    unawaited(to(95).then((r) => result = r));
    for (var i = 0; i < 40 && result == null; i++) {
      await tester.pump(const Duration(milliseconds: 700));
    }
    expect(result, RevealResult.shown);
    expect(find.text('95'), findsOneWidget);
    expect(jump.tinted, '95');
    await tester.pump(const Duration(seconds: 2));
    expect(jump.tinted, isNull);
    jump.dispose();
  });

  testWidgets('a second jump drops the first', (tester) async {
    await pump(tester);
    final hold = Completer<void>();
    final first = to(150, hold: hold);
    RevealResult? second;
    unawaited(to(40).then((r) => second = r));
    await frames(tester);
    hold.complete();
    expect(await first, RevealResult.dropped);
    expect(second, RevealResult.shown);
    expect(jump.tinted, '40');
    jump.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a second jump that gets nowhere takes the tint of the first '
      'along', (tester) async {
    await pump(tester);
    RevealResult? first;
    unawaited(to(90).then((r) => first = r));
    await tester.pump();
    expect(jump.tinted, '90');
    expect(await to(5000, pages: 0), RevealResult.notReached);
    await frames(tester);
    expect(first, RevealResult.dropped);
    expect(jump.tinted, isNull);
    jump.dispose();
  });

  testWidgets('closed while it pages: dropped, and nothing is told', (
    tester,
  ) async {
    await pump(tester);
    var told = 0;
    jump.addListener(() => told++);
    final hold = Completer<void>();
    final result = to(150, hold: hold);
    await tester.pumpWidget(const SizedBox());
    jump.dispose();
    hold.complete();
    expect(await result, RevealResult.dropped);
    expect(told, 0);
  });
}
