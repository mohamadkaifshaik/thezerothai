import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_state.dart';
import 'package:dzeroth/features/timeline/presentation/widgets/new_posts_pill.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('shows the count, one avatar per author and taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        NewPostsPill(
          count: 4,
          onTap: () => taps++,
          authors: const [
            NewPostAuthor(userId: 'a', name: 'Ann Lee'),
            NewPostAuthor(userId: 'b', name: 'Bo Chen'),
            NewPostAuthor(userId: 'c', name: 'Cy Dunn'),
          ],
        ),
      ),
    );
    expect(find.text('Show 4 new posts'), findsOneWidget);
    expect(find.byType(AppAvatar), findsNWidgets(3));
    await tester.tap(find.byType(NewPostsPill));
    expect(taps, 1);
  });

  testWidgets('without authors there are no avatars', (tester) async {
    await tester.pumpWidget(_host(NewPostsPill(count: 1, onTap: () {})));
    expect(find.text('Show 1 new post'), findsOneWidget);
    expect(find.byType(AppAvatar), findsNothing);
  });

  testWidgets('one button "Show new posts" in a polite live region', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(NewPostsPill(count: 2, onTap: () {})));
    final node = tester.getSemantics(find.bySemanticsLabel('Show new posts'));
    expect(node.value, '2 new posts');
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.flagsCollection.isLiveRegion, isTrue);
    handle.dispose();
  });

  testWidgets('fits a small phone at twice the text size, words whole', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: NewPostsPill(
              count: 12,
              onTap: () {},
              authors: const [
                NewPostAuthor(userId: 'a', name: 'Ann Lee'),
                NewPostAuthor(userId: 'b', name: 'Bo Chen'),
                NewPostAuthor(userId: 'c', name: 'Cy Dunn'),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(NewPostsPill)).width, lessThan(321));
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Show 12 new posts'))
          .didExceedMaxLines,
      isFalse,
    );
  });
}
