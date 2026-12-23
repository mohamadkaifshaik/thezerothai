import 'package:dzeroth/core/session/user_ids.dart';
import 'package:dzeroth/features/posts/presentation/thread/conversation_people_card.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/thread_shell_rig.dart';

pb.PostView _post(String id, String author, {String replyTo = ''}) =>
    pb.PostView(
      post: pb.Post(
        postId: id,
        replyToPostId: replyTo,
        author: common.AuthorSnapshot(userId: author, handle: author),
      ),
    );

/// [n] people answer the plan post.
List<pb.PostView> _crowd(int n) => [
  planPostThread().first,
  for (var i = 0; i < n; i++)
    planPostThread().last.deepCopy()
      ..post.postId = postId(20 + i)
      ..post.author = common.AuthorSnapshot(
        userId: 'u$i',
        handle: 'person$i',
        displayName: 'Person $i',
      ),
];

void main() {
  group('who is in the conversation', () {
    List<String> of(ThreadState state, {String? viewer}) => [
      for (final p in conversationPeople(state, viewerUserId: viewer)) p.userId,
    ];

    test('each once, without the author, the viewer and deleted accounts', () {
      final state = ThreadState(
        focal: _post('b', 'author', replyTo: 'a'),
        parent: _post('a', 'asked'),
        replies: [
          _post('c', 'dev', replyTo: 'b'),
          _post('d', 'me', replyTo: 'b'),
          _post('e', 'dev', replyTo: 'b'),
          _post('f', kUnavailableUserId, replyTo: 'b'),
          _post('g', 'tara', replyTo: 'b'),
          _post('h', 'author', replyTo: 'g'),
        ],
        subReplies: {
          'c': [_post('i', 'neha', replyTo: 'c')],
        },
      );
      expect(of(state, viewer: 'me'), ['asked', 'dev', 'neha', 'tara']);
    });

    test('blocked people are not offered', () {
      final state = ThreadState(
        focal: _post('b', 'author'),
        replies: [_post('c', 'dev', replyTo: 'b')],
        hiddenAuthors: const {'dev'},
      );
      expect(of(state), isEmpty);
    });

    test('nothing while the post loads', () {
      expect(of(const ThreadState()), isEmpty);
    });
  });

  group('beside the post', () {
    const title = 'Also in this conversation';
    Finder inColumn(Finder f) =>
        find.descendant(of: find.byType(AppSideColumn), matching: f);

    Future<ThreadShellRig> open(
      WidgetTester tester, {
      required List<pb.PostView> thread,
      double width = 1440,
      Set<String> flags = kPlanPostFlags,
    }) async {
      final rig = ThreadShellRig(thread: thread);
      await rig.pump(
        tester,
        open: postId(1),
        size: Size(width, 900),
        flags: flags,
      );
      return rig;
    }

    testWidgets('desktop: its people with Follow, asked for in one call', (
      tester,
    ) async {
      final rig = await open(tester, thread: planPostThread());
      expect(inColumn(find.text(title)), findsOneWidget);
      expect(inColumn(find.text('Dev Shah')), findsOneWidget);
      expect(inColumn(find.text('Tara Iyer')), findsOneWidget);
      expect(inColumn(find.text('Ananya Rao')), findsNothing);
      expect(inColumn(find.text('Follow')), findsNWidgets(2));
      expect(inColumn(find.text('Show more')), findsNothing);
      final asked = verify(
        () => rig.graph.relationshipsFor(captureAny()),
      ).captured;
      expect(asked, hasLength(1));
      expect(asked.single, unorderedEquals(['devshah', 'tara']));
    });

    testWidgets('three at first, ten after Show more', (tester) async {
      await open(tester, thread: _crowd(12));
      expect(inColumn(find.textContaining('Person ')), findsNWidgets(3));
      await tester.tap(inColumn(find.text('Show more')));
      await tester.pumpAndSettle();
      expect(inColumn(find.textContaining('Person ')), findsNWidgets(10));
      expect(inColumn(find.text('Show more')), findsNothing);
    });

    testWidgets('a post without replies has no box, and nothing is asked', (
      tester,
    ) async {
      final rig = await open(tester, thread: [planPostThread().first]);
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text(title), findsNothing);
      verifyNever(() => rig.graph.relationshipsFor(any()));
    });

    testWidgets('a tablet and a viewer without follows have none', (
      tester,
    ) async {
      var rig = await open(tester, thread: planPostThread(), width: 1024);
      expect(find.text(title), findsNothing);
      verifyNever(() => rig.graph.relationshipsFor(any()));
      rig = await open(
        tester,
        thread: planPostThread(),
        flags: kPlanPostFlags.difference({'graph'}),
      );
      expect(find.text(title), findsNothing);
      verifyNever(() => rig.graph.relationshipsFor(any()));
    });
  });
}
