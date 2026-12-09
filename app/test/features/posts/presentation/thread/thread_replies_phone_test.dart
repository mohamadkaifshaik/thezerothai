import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/thread_shell_rig.dart';

// Screen 41 on a phone: a two-post thread by its author, the reply box, then
// "Replies · N" with who each reply answers.

pb.PostView _reply(
  int n, {
  required int to,
  required String toHandle,
  required String text,
  String userId = 'u-other',
  String handle = 'kiranm',
  String name = 'Kiran M',
}) => pb.PostView(
  post: pb.Post(
    postId: postId(n),
    text: text,
    author: common.AuthorSnapshot(
      userId: userId,
      handle: handle,
      displayName: name,
    ),
    conversationId: postId(1),
    replyToPostId: postId(to),
    replyToHandle: toHandle,
  ),
);

/// Posts 1 and 2 by the author, then:
/// 11 Kiran answers post 1; 12 Neha answers post 2; 13 the author answers
/// 11; 14 Arjun answers 11 (folded); 15 Rhea answers 12.
List<pb.PostView> _thread() => [
  ...selfThread().take(2),
  _reply(
    11,
    to: 1,
    toHandle: kThreadAuthor.handle,
    text: 'How long did the migration take?',
  ),
  _reply(
    12,
    to: 2,
    toHandle: kThreadAuthor.handle,
    text: 'Same question for the pipeline!',
    userId: 'u-neha',
    handle: 'nehas',
    name: 'Neha S',
  ),
  _reply(
    13,
    to: 11,
    toHandle: 'kiranm',
    text: 'About two weeks.',
    userId: kThreadAuthor.userId,
    handle: kThreadAuthor.handle,
    name: 'Mohamad',
  ),
  _reply(
    14,
    to: 11,
    toHandle: 'kiranm',
    text: 'Longer for us.',
    userId: 'u-arjun',
    handle: 'arjunp',
    name: 'Arjun P',
  ),
  _reply(
    15,
    to: 12,
    toHandle: 'nehas',
    text: 'Me too.',
    userId: 'u-rhea',
    handle: 'rhead',
    name: 'Rhea D',
  ),
];

Finder _card(int n) => find.byWidgetPredicate(
  (w) => w is PostCard && w.view.post.postId == postId(n),
);

Future<ThreadShellRig> _open(
  WidgetTester tester, {
  List<pb.PostView>? thread,
  int open = 2,
}) async {
  final rig = ThreadShellRig(thread: thread ?? _thread());
  await rig.pump(tester, open: postId(open));
  return rig;
}

void main() {
  testWidgets('header: Post, Thread · 2 posts, 60 dp and a hairline', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Post'), findsOneWidget);
    expect(find.text('Thread · 2 posts'), findsOneWidget);
    expect(tester.getSize(find.byType(PostPageHeader)).height, 61);
    expect(tester.getSize(find.byTooltip('Back')), const Size.square(44));
  });

  testWidgets(
    'the author posts share one rail; the opened last post is tinted',
    (tester) async {
      await _open(tester);
      // One rail, from the first post into the second; none under the last.
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == AppThread.rail,
        ),
        findsOneWidget,
      );
      final tint = find.ancestor(
        of: _card(2),
        matching: find.byKey(const ValueKey('open-post-highlight')),
      );
      expect(tester.widget<ColoredBox>(tint).color, AppThread.openPost);
      expect(
        find.ancestor(
          of: _card(1),
          matching: find.byKey(const ValueKey('open-post-highlight')),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('docked bottom reply composer sits below the scroll view', (
    tester,
  ) async {
    await _open(tester);
    final box = find.text('Post your reply');
    expect(box, findsOneWidget);
    expect(
      find.ancestor(of: box, matching: find.byType(CustomScrollView)),
      findsNothing,
    );
    expect(
      tester.getRect(box).top,
      greaterThan(tester.getRect(_card(2)).bottom),
    );
    // Empty, the bar offers Expand; Reply comes with text.
    expect(find.byTooltip('Expand reply'), findsOneWidget);
    expect(find.text('Newest'), findsOneWidget);
  });

  testWidgets('Replies count, Replying to, On: line and the Author tag', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Replies · 5'), findsOneWidget);
    // Top-level: 11 answers the first post (no context line), 12 answers the
    // second (the "On:" line names it).
    expect(find.text('Replying to @${kThreadAuthor.handle}'), findsNWidgets(2));
    expect(find.text('On: “${kSelfThreadTexts[1]}”'), findsOneWidget);
    final chip = find.byKey(const ValueKey('reply-context'));
    expect(chip, findsOneWidget);
    expect(find.descendant(of: _card(12), matching: chip), findsOneWidget);
    // The author's own reply wears the tag; others do not.
    await tester.scrollUntilVisible(
      find.text('About two weeks.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.descendant(of: _card(13), matching: find.text('Author')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _card(11), matching: find.text('Author')),
      findsNothing,
    );
  });

  testWidgets('replies to a reply sit indented; the rest fold', (tester) async {
    await _open(tester);
    await tester.scrollUntilVisible(
      find.text('About two weeks.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final top = tester.getTopLeft(
      find.text('How long did the migration take?'),
    );
    final nested = tester.getTopLeft(find.text('About two weeks.'));
    // The 52 dp indent, less the nested avatar being 8 dp narrower.
    expect(
      nested.dx - top.dx,
      AppThread.nestedIndent - (40 - AppThread.nestedAvatar),
    );
    expect(
      tester.getSize(
        find.descendant(of: _card(13), matching: find.byType(AppAvatar)).first,
      ),
      const Size.square(AppThread.nestedAvatar),
    );
    expect(
      tester.getSize(
        find.descendant(of: _card(11), matching: find.byType(AppAvatar)).first,
      ),
      const Size.square(40),
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('reply-${postId(13)}')),
        matching: find.byKey(const ValueKey('nested-rail')),
      ),
      findsOneWidget,
    );
    // The second reply to 11 is folded.
    expect(find.text('Longer for us.'), findsNothing);
    final more = find.text('Show 1 more reply');
    await tester.scrollUntilVisible(
      more,
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(more, findsOneWidget);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Longer for us.'), findsOneWidget);
    expect(find.textContaining('more repl'), findsNothing);
  });

  testWidgets('Reply on a reply opens the reply view for that reply', (
    tester,
  ) async {
    await _open(tester);
    await tester.scrollUntilVisible(
      find.text('How long did the migration take?'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: _card(11),
        matching: find.bySemanticsLabel(RegExp('Reply')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reply target ${postId(11)}'), findsOneWidget);
  });

  testWidgets('a reply the viewer sends appears tinted first, marked Sent', (
    tester,
  ) async {
    final rig = ThreadShellRig(thread: _thread());
    rig.replyResult = _reply(
      20,
      to: 11,
      toHandle: 'kiranm',
      text: 'Saving this thread.',
      userId: 'uid-1',
      handle: 'me',
      name: 'You',
    );
    await rig.pump(tester, open: postId(2));
    await tester.scrollUntilVisible(
      find.text('How long did the migration take?'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: _card(11),
        matching: find.bySemanticsLabel(RegExp('Reply')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send reply'));
    await tester.pumpAndSettle();
    expect(find.text('Replies · 6'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    final mine = find.text('Saving this thread.');
    expect(mine, findsOneWidget);
    final tint = find.ancestor(
      of: mine,
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == AppThread.ownReply,
      ),
    );
    expect(tint, findsOneWidget);
  });
}
