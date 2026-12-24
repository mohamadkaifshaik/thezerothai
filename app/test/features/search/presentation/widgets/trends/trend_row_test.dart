import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/widgets/trends/trend_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/primitives/display/app_facepile.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A trend's row: its place, what changed since yesterday, and who is on it.
void main() {
  Future<void> pump(WidgetTester tester, Trend trend, {bool detailed = true}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TrendRow(trend: trend, detailed: detailed, onTap: () {}),
          ),
        ),
      );

  Trend trend({int rank = 2, int? before, int people = 0}) => Trend(
    tag: 'go',
    rank: rank,
    postCount: Int64(2100),
    previousRank: before,
    people: [
      for (var i = 0; i < people; i++)
        common.AuthorSnapshot(userId: 'u$i', handle: 'h$i', displayName: 'P$i'),
    ],
  );

  for (final (name, before, line) in const [
    ('up', 9, '2.1K posts, up from 9th'),
    ('down', 1, '2.1K posts, down from 1st'),
    ('the same', 2, '2.1K posts'),
    ('new', 0, '2.1K posts, new today'),
    ('nothing to compare with', null, '2.1K posts'),
  ]) {
    testWidgets('$name: "$line"', (tester) async {
      await pump(tester, trend(before: before));
      expect(find.text('2'), findsOneWidget);
      expect(find.text('#go'), findsOneWidget);
      expect(find.text(line), findsOneWidget);
      expect(find.bySemanticsLabel('Number 2, #go, $line'), findsOneWidget);
    });
  }

  testWidgets('who is on it, and only where the row has room', (tester) async {
    await pump(tester, trend(before: 0, people: 3));
    expect(
      tester.widget<AppFacepile>(find.byType(AppFacepile)).items,
      hasLength(3),
    );
    await pump(tester, trend(before: 0, people: 3), detailed: false);
    expect(find.byType(AppFacepile), findsNothing);
    expect(find.text('2.1K posts'), findsOneWidget);
  });

  testWidgets('a tag that was just posted has no place and no count', (
    tester,
  ) async {
    await pump(tester, Trend(tag: 'fresh'));
    expect(find.text('Just posted'), findsOneWidget);
    expect(find.bySemanticsLabel('#fresh, Just posted'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.textContaining('posts'), findsNothing);
  });
}
