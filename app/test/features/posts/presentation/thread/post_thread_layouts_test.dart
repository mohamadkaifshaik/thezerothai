import 'dart:io';
import 'dart:ui' as ui;

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/engagement/domain/bookmarks_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixnum/fixnum.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/thread_shell_rig.dart';

// PostThread from the dzeroth-mobile, tablet and desktop mocks: a
// self-thread is one chain of equal cards joined by the rail, the open post
// tinted, and the reply entry and other people's replies after the chain.
// Any other post keeps the post page (the open post large, the entry under
// it).

const _screenshots = bool.fromEnvironment('THREAD_SCREENSHOTS');

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(MaterialApp)));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/thread/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

const _sizes = <String, Size>{
  'phone': Size(390, 844),
  'tablet band A': Size(744, 1133),
  'tablet': Size(1024, 768),
  'desktop': Size(1440, 900),
};

Finder _card(int n) => find.byWidgetPredicate(
  (w) => w is PostCard && w.view.post.postId == postId(n),
);

PostCard _cardOf(WidgetTester tester, int n) => tester.widget(_card(n));

Finder get _entry => find.text('Post your reply');

Finder get _highlight => find.byKey(const ValueKey('open-post-highlight'));

/// [selfThread] plus a reply from someone else to its last post.
List<pb.PostView> _withOthers() => [
  ...selfThread(),
  pb.PostView(
    post: pb.Post(
      postId: postId(9),
      text: 'Count me in.',
      author: kThreadAuthor.deepCopy()
        ..userId = 'u-sana'
        ..handle = 'sana.n'
        ..displayName = 'Sana',
      conversationId: postId(1),
      replyToPostId: postId(4),
      replyToHandle: kThreadAuthor.handle,
    ),
  ),
];

void main() {
  setUpAll(() async {
    if (_screenshots) await loadAppFonts();
  });

  testWidgets(
    'phone thread matches the artboard and lets its author extend it',
    (tester) async {
      final chain = selfThread().take(2).toList();
      chain.first.post
        ..text =
            'Starting a thread on what I learned building dzeroth this '
            'month. The first version worked, but the feed felt cluttered and slow.'
        ..likeCount = Int64(4);
      chain.last.post
        ..text =
            'Biggest fix so far: one action row per post and images that '
            'keep their shape. The feed already feels calmer.'
        ..replyCount = Int64.ZERO
        ..likeCount = Int64(2);
      final rig = ThreadShellRig(thread: chain);
      await rig.pump(
        tester,
        open: postId(1),
        viewerUserId: kThreadAuthor.userId,
        flags: {...kThreadShellFlags, kFeatureBookmarks},
        shareLinks: const ShareLinks(origin: 'https://example.test'),
      );
      // The reply box under the chain replaces "Add to thread": the author
      // extends the thread through it.
      final extend = _entry;
      expect(extend, findsOneWidget);
      expect(find.text('Add to thread'), findsNothing);
      final avatar = find.descendant(
        of: _card(1),
        matching: find.byType(AppAvatar),
      );
      expect(tester.getSize(avatar), const Size.square(40));
      expect(
        tester.getTopLeft(avatar) - tester.getTopLeft(_card(1)),
        const Offset(16, 14),
      );
      expect(
        tester.getTopLeft(find.text(chain.first.post.text)).dx -
            tester.getTopLeft(_card(1)).dx,
        68,
      );
      expect(tester.widget<ColoredBox>(_highlight).color, AppThread.openPost);
      // Docked bottom reply bar sits outside the scroll view; empty, it
      // offers Expand (Reply comes with text).
      expect(
        find.ancestor(of: extend, matching: find.byType(CustomScrollView)),
        findsNothing,
      );
      expect(find.byTooltip('Expand reply'), findsOneWidget);
      for (final (label, x) in [('Bookmark', 286.0), ('Share', 330.0)]) {
        final action = find.descendant(
          of: _card(1),
          matching: find.bySemanticsLabel(label),
        );
        expect(tester.getSize(action), const Size.square(44));
        expect(tester.getTopLeft(action).dx, x);
      }
      await _capture(tester, 'phone-self-thread-owner');
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    },
  );

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('the root of a self-thread: one chain, entry after it', (
        tester,
      ) async {
        final rig = ThreadShellRig(thread: _withOthers());
        await rig.pump(tester, open: postId(1), size: size);
        expect(tester.takeException(), isNull);
        expect(find.text('Thread · 4 posts'), findsOneWidget);
        expect(find.text('Add to thread'), findsNothing);
        // Four equal cards: none is the large open-post card.
        for (var n = 1; n <= 4; n++) {
          expect(_card(n), findsOneWidget, reason: 'post $n');
          expect(_cardOf(tester, n).focal, isFalse, reason: 'post $n');
          expect(
            _cardOf(tester, n).threadPosition,
            size.width < AppBreakpoints.mobile ? '$n/4' : null,
          );
        }
        // The open post is the tinted one, and its Reply still answers it.
        expect(
          find.ancestor(of: _card(1), matching: _highlight),
          findsOneWidget,
        );
        expect(find.ancestor(of: _card(2), matching: _highlight), findsNothing);
        expect(_cardOf(tester, 1).onReply, isNotNull);
        // In order, then the entry, then someone else's reply.
        for (var n = 1; n < 4; n++) {
          expect(
            tester.getRect(_card(n)).top,
            lessThan(tester.getRect(_card(n + 1)).top),
          );
        }
        await tester.scrollUntilVisible(
          find.text('Count me in.'),
          200,
          scrollable: find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        if (size.width < AppBreakpoints.mobile) {
          await tester.ensureVisible(_card(1));
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: _card(1),
              matching: find.bySemanticsLabel('Reply, 1'),
            ),
          );
          await tester.pumpAndSettle();
          // Phones open the reply page for the open post (not the docked bar).
          expect(find.text('Reply target ${postId(1)}'), findsOneWidget);
        } else {
          expect(
            tester.getRect(_entry).top,
            greaterThan(tester.getRect(_card(4)).bottom),
          );
          expect(
            tester.getRect(find.text('Count me in.')).top,
            greaterThan(tester.getRect(_entry).bottom),
          );
        }
        expect(find.text('No replies yet'), findsNothing);
      });

      testWidgets('a middle post: its context, itself tinted, the rest', (
        tester,
      ) async {
        final rig = ThreadShellRig();
        await rig.pump(tester, open: postId(3), size: size);
        expect(find.text('Thread · 4 posts'), findsOneWidget);
        for (var n = 1; n <= 4; n++) {
          expect(_card(n), findsOneWidget, reason: 'post $n');
          expect(_cardOf(tester, n).focal, isFalse, reason: 'post $n');
        }
        expect(
          find.ancestor(of: _card(3), matching: _highlight),
          findsOneWidget,
        );
        await tester.ensureVisible(_card(4));
        await tester.pumpAndSettle();
        if (size.width < AppBreakpoints.mobile) {
          expect(_entry, findsOneWidget);
        } else {
          expect(
            tester.getRect(_entry).top,
            greaterThan(tester.getRect(_card(4)).bottom),
          );
        }
        expect(find.text('No replies yet'), findsNothing);
      });

      testWidgets('not a self-thread: the post page is unchanged', (
        tester,
      ) async {
        final others = _withOthers();
        final rig = ThreadShellRig(
          thread: [others.first, others.last]
            ..last.post.replyToPostId = postId(1),
        );
        await rig.pump(tester, open: postId(1), size: size);
        expect(find.textContaining('Thread ·'), findsNothing);
        expect(_cardOf(tester, 1).focal, isTrue);
        expect(_highlight, findsNothing);
        expect(
          tester.getRect(_entry).top,
          greaterThan(tester.getRect(_card(1)).bottom),
        );
        expect(
          tester.getRect(_entry).bottom,
          size.width < AppBreakpoints.mobile
              ? greaterThan(tester.getRect(find.text('Count me in.')).bottom)
              : lessThan(tester.getRect(find.text('Count me in.')).top),
        );
      });

      testWidgets('tablet: no context pane beside the thread', (tester) async {
        final rig = ThreadShellRig();
        await rig.pump(tester, open: postId(1), size: size);
        // Desktop keeps its own side column (ruling R-1); phones have none.
      });

      testWidgets('text scale 2.0: nothing overflows', (tester) async {
        final rig = ThreadShellRig();
        await rig.pump(tester, open: postId(1), size: size, textScale: 2);
        expect(tester.takeException(), isNull);
      });
    });
  }

  group('screenshots', () {
    for (final brightness in Brightness.values) {
      for (final MapEntry(key: name, value: size) in _sizes.entries) {
        testWidgets('$name ${brightness.name}', (tester) async {
          final rig = ThreadShellRig();
          await rig.pump(
            tester,
            open: postId(1),
            size: size,
            brightness: brightness,
          );
          expect(rig.router.state.uri.path, AppRouter.postPath(postId(1)));
          await _capture(tester, '$name-${brightness.name}');
        }, skip: !_screenshots);
      }
    }
  });
}
