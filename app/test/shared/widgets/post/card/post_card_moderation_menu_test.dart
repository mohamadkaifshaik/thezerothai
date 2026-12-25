import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/post/menus/post_moderation_control.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/posts_fixtures.dart';

/// "Remove from Community" in a post's overflow menu. The card reads no
/// provider: the community screen hands it a [PostModerationControl] only when
/// the server says the viewer moderates.
void main() {
  late List<String> hidden;
  late List<String> restored;
  late List<String> reasons;
  Object? hideFails;

  PostModerationControl control() => PostModerationControl(
    communityId: '77',
    communityName: 'Chess club',
    rules: const ['Be kind', 'Stay on topic'],
    onHide: (id, reason) async {
      hidden.add(id);
      reasons.add(reason);
      final e = hideFails;
      if (e != null) throw e;
    },
    onRestore: (id) async => restored.add(id),
  );

  pb.PostView view({String communityId = '77', String author = 'someone'}) =>
      pb.PostView(
        post: pb.Post(
          postId: postId(7),
          kind: pb.PostKind.POST_KIND_POST,
          text: 'hello world',
          author: common.AuthorSnapshot(userId: author, handle: 'kaif'),
          community: communityId.isEmpty
              ? null
              : pb.CommunityRef(id: communityId, name: 'Chess club'),
        ),
      );

  setUp(() {
    hidden = [];
    restored = [];
    reasons = [];
    hideFails = null;
  });

  Future<void> open(
    WidgetTester tester,
    pb.PostView post, {
    PostModerationControl? mod,
    bool reports = false,
    String viewer = 'viewer',
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: PostCard(
              view: post,
              viewerUserId: viewer,
              graphActionsEnabled: false,
              reportsEnabled: reports,
              moderationControl: mod,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
  }

  testWidgets('a moderator sees the row on a post of this community', (
    tester,
  ) async {
    await open(tester, view(), mod: control());
    await openMenu(tester);
    expect(find.text('Remove from community'), findsOneWidget);
  });

  testWidgets('with reports off the menu still exists for a moderator', (
    tester,
  ) async {
    await open(tester, view(), mod: control(), reports: false);
    expect(find.byTooltip('More options'), findsOneWidget);
  });

  testWidgets('no control (a member): no row, and no menu without others', (
    tester,
  ) async {
    await open(tester, view());
    expect(find.byTooltip('More options'), findsNothing);
  });

  testWidgets('a post of another community or none gets no row', (
    tester,
  ) async {
    await open(tester, view(communityId: '99'), mod: control());
    expect(find.byTooltip('More options'), findsNothing);
    await open(tester, view(communityId: ''), mod: control());
    expect(find.byTooltip('More options'), findsNothing);
  });

  testWidgets('confirm, hide, then Undo restores', (tester) async {
    await open(tester, view(), mod: control());
    await openMenu(tester);
    await tester.tap(find.text('Remove from community'));
    await tester.pumpAndSettle();
    expect(find.text('Remove this post from Chess club?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(hidden, [postId(7)]);
    expect(find.text('Removed from Chess club.'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(restored, [postId(7)]);
    expect(find.text('Restored to Chess club.'), findsOneWidget);
  });

  testWidgets('the reason is a rule in a tap, or the moderator\'s own words '
      'on one line', (tester) async {
    await open(tester, view(), mod: control());
    for (final reason in ['Rule 2, Stay on topic', 'Sells things here']) {
      await openMenu(tester);
      await tester.tap(find.text('Remove from community'));
      await tester.pumpAndSettle();
      if (reason.startsWith('Rule')) {
        await tester.tap(find.widgetWithText(AppFilterPill, reason));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          reason,
        );
      } else {
        await tester.enterText(find.byType(TextField), ' Sells  things here ');
      }
      await tester.pump();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(reasons.last, reason);
    }
  });

  testWidgets('a reason over the limit cannot be sent', (tester) async {
    await open(tester, view(), mod: control());
    await openMenu(tester);
    await tester.tap(find.text('Remove from community'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'x' * 161);
    await tester.pump();
    expect(find.text('At most 160 characters.'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(hidden, isEmpty);
  });

  testWidgets('Cancel hides nothing', (tester) async {
    await open(tester, view(), mod: control());
    await openMenu(tester);
    await tester.tap(find.text('Remove from community'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(hidden, isEmpty);
  });

  testWidgets('a refusal is a friendly sentence with Retry', (tester) async {
    hideFails = CommunityForbiddenException(
      CommunityForbiddenReason.notModerator,
    );
    await open(tester, view(), mod: control());
    await openMenu(tester);
    await tester.tap(find.text('Remove from community'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Only moderators can do that.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  group('pin to community', () {
    late List<(String, bool)> pins;
    Object? pinFails;

    PostModerationControl pinControl({List<String> pinned = const []}) =>
        PostModerationControl(
          communityId: '77',
          communityName: 'Chess club',
          onHide: (id, _) async => hidden.add(id),
          onRestore: (id) async => restored.add(id),
          pinnedPostIds: pinned,
          onSetPin: (id, on) async {
            pins.add((id, on));
            final e = pinFails;
            if (e != null) throw e;
          },
        );

    setUp(() {
      pins = [];
      pinFails = null;
    });

    testWidgets('an unpinned post offers Pin, and it pins', (tester) async {
      await open(tester, view(), mod: pinControl());
      await openMenu(tester);
      await tester.tap(find.text('Pin to community'));
      await tester.pumpAndSettle();
      expect(pins, [(postId(7), true)]);
      expect(find.text('Pinned to the top of Chess club.'), findsOneWidget);
    });

    testWidgets('a pinned post offers Unpin', (tester) async {
      await open(tester, view(), mod: pinControl(pinned: [postId(7)]));
      await openMenu(tester);
      await tester.tap(find.text('Unpin from community'));
      await tester.pumpAndSettle();
      expect(pins, [(postId(7), false)]);
      expect(find.text('Unpinned.'), findsOneWidget);
    });

    testWidgets('the fourth pin reads the cap, with no Retry', (tester) async {
      pinFails = const LimitReachedException('x', quota: 'community_pins');
      await open(tester, view(), mod: pinControl());
      await openMenu(tester);
      await tester.tap(find.text('Pin to community'));
      await tester.pumpAndSettle();
      expect(
        find.text('A community can pin up to 3 posts. Unpin one first.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('no row without onSetPin, or on a reply', (tester) async {
      await open(tester, view(), mod: control());
      await openMenu(tester);
      expect(find.text('Pin to community'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      final reply = view()..post.kind = pb.PostKind.POST_KIND_REPLY;
      await open(tester, reply, mod: pinControl());
      await openMenu(tester);
      expect(find.text('Pin to community'), findsNothing);
    });
  });
}
