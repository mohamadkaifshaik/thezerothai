import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/rigs/thread_shell_rig.dart';

// The PostDetail board: the opened post is larger than its replies, its
// counts sit on one line, and an answer is joined to its reply by a thin
// rail, the same on a phone, a tablet and a desktop.

const _sizes = <String, Size>{
  'phone': Size(390, 1600),
  'tablet': Size(820, 1600),
  'desktop': Size(1440, 1600),
};

Finder _card(int n) => find.byWidgetPredicate(
  (w) => w is PostCard && w.view.post.postId == postId(n),
);

Finder _in(int n, Finder what) => find.descendant(of: _card(n), matching: what);

final Finder _rail = find.byKey(const ValueKey('conversation-rail'));

Future<void> _open(
  WidgetTester tester,
  Size size, {
  List<pb.PostView>? thread,
  int open = 1,
  double textScale = 1,
}) => ThreadShellRig(thread: thread ?? planPostThread()).pump(
  tester,
  open: postId(open),
  size: size,
  textScale: textScale,
  flags: kPlanPostFlags,
  shareLinks: const ShareLinks(origin: 'https://example.com'),
);

void main() {
  setUpAll(loadAppFonts);

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group(name, () {
      testWidgets('the opened post: 48 dp photo, counts on one line, five '
          'plain actions from edge to edge', (tester) async {
        await _open(tester, size);

        expect(
          tester.getSize(_in(1, find.byType(AppAvatar)).first),
          const Size.square(48),
        );
        final counts = [
          for (final c in ['3 replies', '3 reposts', '42 likes'])
            tester.getRect(_in(1, find.text(c, findRichText: true))),
        ];
        expect(counts.map((r) => r.top).toSet(), hasLength(1));
        // The numbers are said once: the actions carry none.
        for (final label in ['Reply', 'Repost', 'Like', 'Bookmark', 'Share']) {
          expect(
            _in(1, find.bySemanticsLabel(label)),
            findsOneWidget,
            reason: label,
          );
        }
        final text = tester.getRect(
          find.textContaining('Anyone up', findRichText: true),
        );
        final card = tester.getRect(_card(1));
        final boxes = [
          for (final i in dzActionIcons)
            tester.getRect(
              find.ancestor(
                of: _in(1, findDz(i)),
                matching: find.byType(InkResponse),
              ),
            ),
        ];
        expect(boxes.first.left, text.left);
        expect(boxes.last.right, card.right - 16);
        for (final box in boxes) {
          expect(box.size, const Size.square(48));
        }
      });

      testWidgets('replies: the same rows, no indent, a rail from a reply to '
          'its answer', (tester) async {
        await _open(tester, size);

        final photos = [
          for (final n in [2, 3, 4])
            tester.getRect(_in(n, find.byType(AppAvatar)).first),
        ];
        for (final photo in photos) {
          expect(photo.size, const Size.square(40));
          expect(photo.left, photos.first.left);
        }
        // One rail: under Dev's photo, down to Ananya's.
        expect(_rail, findsNWidgets(2));
        final dev = photos[1].top < photos[0].top ? photos[1] : photos[0];
        final rails = [for (var i = 0; i < 2; i++) tester.getRect(_rail.at(i))]
          ..sort((a, b) => a.top.compareTo(b.top));
        expect(rails.first.center.dx, dev.center.dx);
        expect(rails.first.top, greaterThan(dev.bottom));
        expect(rails.first.bottom, rails.last.top);
        expect(rails.last.bottom, lessThan(photos[1].top));
      });

      testWidgets('a reply says who it answers only when the rail does not', (
        tester,
      ) async {
        await _open(tester, size);
        expect(find.textContaining('Replying to'), findsNothing);
      });

      testWidgets('the author of the post is marked at the end of the row', (
        tester,
      ) async {
        await _open(tester, size);
        expect(find.text('Author'), findsOneWidget);
        final mark = tester.getRect(_in(3, find.text('Author')));
        final time = tester.getRect(_in(3, find.textContaining('@ananya')));
        expect(mark.left, greaterThan(time.right));
        expect(tester.getRect(_card(3)).right - mark.right, lessThan(80));
      });

      testWidgets('a reply has the five actions, no wider than 460', (
        tester,
      ) async {
        await _open(tester, size);
        final boxes = [
          for (final i in dzActionIcons)
            tester.getRect(
              find.ancestor(
                of: _in(2, findDz(i)),
                matching: find.byType(InkResponse),
              ),
            ),
        ];
        final text = tester.getRect(find.text('In. Bringing the flask.'));
        // The first glyph stands on the text's edge.
        expect(tester.getRect(_in(2, findDz(DzIcons.reply))).left, text.left);
        expect(boxes.last.right - boxes.first.left, lessThanOrEqualTo(480));
        // The same places in every row, whatever the counts.
        for (final (i, icon) in dzActionIcons.indexed) {
          expect(
            tester.getRect(_in(4, findDz(icon))).left,
            closeTo(tester.getRect(_in(2, findDz(icon))).left, 4),
            reason: '$i',
          );
        }
        expect(_in(2, find.byTooltip('More options')), findsOneWidget);
      });

      testWidgets('the heading: "3 replies" on the page, with the order', (
        tester,
      ) async {
        await _open(tester, size);
        final heading = find.descendant(
          of: find.byKey(const ValueKey('replies-heading')),
          matching: find.text('3 replies'),
        );
        expect(heading, findsOneWidget);
        expect(
          tester.getRect(find.text('Newest')).left,
          greaterThan(tester.getRect(heading).right),
        );
      });

      testWidgets('nothing overflows at twice the text size', (tester) async {
        await _open(tester, size, textScale: 2);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a post nobody answered or liked has no line of zeros', (
    tester,
  ) async {
    final alone = planPostThread().first
      ..post.replyCount = Int64.ZERO
      ..post.repostCount = Int64.ZERO
      ..post.likeCount = Int64(1);
    await _open(tester, _sizes['phone']!, thread: [alone]);
    expect(find.text('1 like', findRichText: true), findsOneWidget);
    expect(find.textContaining('repost', findRichText: true), findsNothing);
    expect(find.text('0 replies', findRichText: true), findsNothing);
  });

  testWidgets('a tap on the replies count goes to the replies', (tester) async {
    await _open(tester, const Size(390, 500));
    final heading = find.byKey(const ValueKey('replies-heading'));
    final before = tester.getRect(heading).top;
    await tester.ensureVisible(
      find.text('3 replies', findRichText: true).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('3 replies').first);
    await tester.pumpAndSettle();
    expect(tester.getRect(heading).top, lessThan(before));
    expect(tester.getRect(heading).top, lessThan(120));
  });

  testWidgets('an answer to someone further up says so', (tester) async {
    final thread = planPostThread();
    // Tara answers Dev too, after Ananya: the row above is not who it answers.
    thread.last.post
      ..replyToPostId = postId(2)
      ..replyToHandle = 'devshah';
    await _open(tester, _sizes['phone']!, thread: thread);
    await tester.tap(find.text('Show 1 more reply'));
    await tester.pumpAndSettle();
    expect(
      _in(4, find.text('Replying to @devshah', findRichText: true)),
      findsOneWidget,
    );
    expect(
      _in(3, find.textContaining('Replying to', findRichText: true)),
      findsNothing,
    );
  });

  testWidgets("an author's thread: the opened post is the large one, no "
      'tint, the rest are rows', (tester) async {
    await _open(tester, _sizes['phone']!, thread: selfThread(), open: 2);
    expect(find.byKey(const ValueKey('open-post-highlight')), findsNothing);
    PostCard card(int n) => tester.widget(_card(n));
    expect(card(2).focal, isTrue);
    for (final n in [1, 3, 4]) {
      expect(card(n).focal, isFalse);
      expect(card(n).inConversation, isTrue);
    }
    expect(find.textContaining('2 of 4', findRichText: true), findsOneWidget);
    // The rail runs into the opened post's photo, straight.
    final photo = tester.getRect(_in(2, find.byType(AppAvatar)).first);
    final above = tester.getRect(_in(1, find.byType(AppAvatar)).first);
    expect(photo.center.dx, above.center.dx);
  });
}
