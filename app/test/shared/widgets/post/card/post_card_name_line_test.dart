import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/rigs/theme_harness.dart';

/// The name and the handle share a post's top line: neither is cut while the
/// line has room, and a line too short for both is split between them.
void main() {
  // Real Inter widths: this is about what fits.
  setUpAll(loadAppFonts);

  Future<void> pump(
    WidgetTester tester, {
    required String name,
    required String handle,
    bool verified = false,
    bool reply = false,
    bool marked = false,
    double width = 390,
    double textScale = 1,
    TextDirection direction = TextDirection.ltr,
  }) => pumpThemed(
    tester,
    Directionality(
      textDirection: direction,
      child: SingleChildScrollView(
        child: PostCard(
          view: pb.PostView(
            post: pb.Post(
              postId: postId(1),
              text: 'hello',
              // Days old, so the line ends with a full date.
              createdAt: ts.Timestamp.fromDateTime(DateTime.utc(2026, 3, 14)),
              author: common.AuthorSnapshot(
                userId: 'u1',
                handle: handle,
                displayName: name,
                verified: verified,
              ),
            ),
          ),
          now: DateTime.utc(2026, 9),
          inConversation: reply,
          threadAuthor: marked,
          graphActionsEnabled: false,
        ),
      ),
    ),
    size: Size(width, 600),
    textScale: textScale,
  );

  RenderParagraph line(WidgetTester tester, Finder of) =>
      tester.renderObject<RenderParagraph>(
        find.descendant(of: of, matching: find.byType(RichText)),
      );
  bool cut(WidgetTester tester, Finder of) =>
      line(tester, of).didExceedMaxLines ||
      line(tester, of).size.width + 0.5 <
          line(tester, of).getMaxIntrinsicWidth(double.infinity);

  testWidgets('a name uses the room a short handle leaves', (tester) async {
    for (final (name, handle) in const [
      ('Vikram Shetty', 'vik'),
      ('Alexandra Johnson', 'alex'),
    ]) {
      await pump(tester, name: name, handle: handle);
      expect(cut(tester, find.text(name)), isFalse, reason: name);
      expect(cut(tester, find.text('@$handle')), isFalse, reason: handle);
    }
  });

  testWidgets('a handle uses the room a short name leaves', (tester) async {
    await pump(tester, name: 'Ira', handle: 'ira_sketches_a_lot');
    expect(cut(tester, find.text('Ira')), isFalse);
    expect(cut(tester, find.text('@ira_sketches_a_lot')), isFalse);
  });

  testWidgets('a short name stays whole beside a handle that is too long', (
    tester,
  ) async {
    await pump(tester, name: 'Ira', handle: 'a_handle_of_thirty_characters_');
    expect(cut(tester, find.text('Ira')), isFalse);
    expect(cut(tester, find.text('@a_handle_of_thirty_characters_')), isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets('both too long: half each (${direction.name})', (tester) async {
      const name = 'A very long display name that does not fit';
      const handle = 'a_handle_of_thirty_characters_';
      await pump(
        tester,
        name: name,
        handle: handle,
        verified: true,
        direction: direction,
      );
      expect(cut(tester, find.text(name)), isTrue);
      expect(
        tester.getSize(find.text(name)).width,
        closeTo(tester.getSize(find.text('@$handle')).width, 1),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a reply\'s line follows the same rule', (tester) async {
    await pump(tester, name: 'Alexandra Johnson', handle: 'al', reply: true);
    expect(cut(tester, find.text('Alexandra Johnson')), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the date is never cut for a long handle', (tester) async {
    for (final reply in [false, true]) {
      await pump(
        tester,
        name: 'Mohamad',
        handle: 'a_handle_of_thirty_characters_',
        reply: reply,
      );
      expect(cut(tester, find.text('Mar 14')), isFalse);
      expect(cut(tester, find.text('Mohamad')), isFalse);
    }
  });

  testWidgets('in a conversation the name stays whole and the handle gives '
      'way', (tester) async {
    await pump(
      tester,
      name: 'Priya Suresh',
      handle: 'priyas_draws_things',
      reply: true,
      width: 300,
    );
    expect(cut(tester, find.text('Priya Suresh')), isFalse);
    expect(cut(tester, find.text('Mar 14')), isFalse);
    expect(cut(tester, find.text('@priyas_draws_things')), isTrue);
  });

  testWidgets('double text: the name keeps its place beside a date, without '
      'the handle', (tester) async {
    for (final reply in [false, true]) {
      await pump(
        tester,
        name: 'Vikram Shetty',
        handle: 'vikram',
        width: 390,
        textScale: 2,
        reply: reply,
      );
      expect(tester.getSize(find.text('Vikram Shetty')).width, greaterThan(90));
      expect(find.text('@vikram'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('beside the "Author" mark the name stays whole and the handle '
      'gives way', (tester) async {
    await pump(
      tester,
      name: 'Alexandra Johnson',
      handle: 'alexandra_j',
      reply: true,
      marked: true,
    );
    expect(cut(tester, find.text('Alexandra Johnson')), isFalse);
    expect(find.text('Author'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no overflow at 320 with double text', (tester) async {
    await pump(
      tester,
      name: 'Alexandra Johnson',
      handle: 'alex',
      verified: true,
      width: 320,
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
