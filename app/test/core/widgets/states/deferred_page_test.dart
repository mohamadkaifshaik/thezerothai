import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/deferred_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    DeferredLibrary library, {
    VoidCallback? onReload,
    bool mayReload = true,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: appLightTheme,
      home: DeferredPage(
        key: UniqueKey(),
        library: library,
        onReload: onReload,
        mayReload: mayReload,
        builder: (_) => const Text('The page'),
      ),
    ),
  );

  testWidgets('the page comes once its library is there', (tester) async {
    final loaded = Completer<void>();
    final library = DeferredLibrary(() => loaded.future);
    await pump(tester, library);
    expect(find.text('The page'), findsNothing);
    loaded.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('The page'), findsOneWidget);
  });

  testWidgets('it is loaded once, and then there at once', (tester) async {
    var loads = 0;
    final library = DeferredLibrary(() async => loads++);
    await pump(tester, library);
    await tester.pump();
    await pump(tester, library);
    expect(find.text('The page'), findsOneWidget);
    expect(loads, 1);
  });

  testWidgets('a load that failed can be tried again', (tester) async {
    var loads = 0;
    final library = DeferredLibrary(() async {
      if (++loads == 1) throw StateError('offline');
    });
    await pump(tester, library);
    await tester.pump();
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.text('The page'), findsOneWidget);
  });

  testWidgets('when it fails again the app is reloaded', (tester) async {
    var reloads = 0;
    final library = DeferredLibrary(() async => throw StateError('old'));
    await pump(tester, library, onReload: () => reloads++);
    for (var i = 0; i < 2; i++) {
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Retry'));
    }
    expect(reloads, 1);
  });

  testWidgets('beside unsent text it only loads again', (tester) async {
    var reloads = 0;
    var loads = 0;
    final library = DeferredLibrary(() async {
      loads++;
      throw StateError('old');
    });
    await pump(tester, library, onReload: () => reloads++, mayReload: false);
    for (var i = 0; i < 3; i++) {
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Retry'));
    }
    expect(reloads, 0);
    expect(loads, 4);
  });

  testWidgets('what cannot be loaded for use says so', (tester) async {
    var fail = true;
    final library = DeferredLibrary(() async {
      if (fail) throw StateError('offline');
    });
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              page = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    library.prepare();
    await tester.pump();
    expect(find.text(kNetworkFailureMessage), findsNothing);

    expect(await loadForUse(page, library), isFalse);
    await tester.pump();
    expect(find.text(kNetworkFailureMessage), findsOneWidget);

    fail = false;
    expect(await loadForUse(page, library), isTrue);
  });
}
