import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../support/rigs/communities_tablet_rig.dart';

const _moderator = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
const _owner = pb.CommunityRole.COMMUNITY_ROLE_OWNER;

ts.Timestamp _ago(Duration d) =>
    ts.Timestamp.fromDateTime(kRigNow.subtract(d).toUtc());

pb.CommunityMember _request(String id, String name) => pb.CommunityMember(
  user: FakeCommunitiesServer.person(id, name.toLowerCase(), name)
    ..since = _ago(const Duration(hours: 2)),
  role: pb.CommunityRole.COMMUNITY_ROLE_REQUESTED,
);

pb.PendingCommunityPost _pending(String id, String text) =>
    pb.PendingCommunityPost(
      postId: id,
      author: FakeCommunitiesServer.person(
        'a$id',
        'writer$id',
        'Writer $id',
      ).user,
      text: text,
      createdAt: _ago(const Duration(hours: 1)),
    );

CommunitiesTabletRig _rig({pb.CommunityRole role = _moderator}) =>
    CommunitiesTabletRig()..server.viewerRole = role;

List<String> _tabs(WidgetTester tester) => [
  for (final tab in tester.widget<AppTabBar>(find.byType(AppTabBar)).tabs)
    tab.label,
];

Future<void> _chip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(AppFilterPill, label);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

Finder _pill(String label) => find.widgetWithText(AppPillButton, label);

void main() {
  group('the page', () {
    testWidgets('the tabs there are and how many wait; the counted lists are '
        'asked for at once, the others when shown', (tester) async {
      final rig = _rig();
      rig.server
        ..requests = [_request('r1', 'Leela'), _request('r2', 'Arjun')]
        ..pending = [_pending('901', 'Progress!')];
      await rig.pump(
        tester,
        location: AppRouter.communityRequestsPath(kRigCommunityId),
        width: 1440,
      );
      expect(_tabs(tester), [
        'Requests, 2',
        'Pending, 1',
        'Hidden',
        'Members',
        'Log',
      ]);
      expect(find.text('Leela'), findsOneWidget);
      expect(rig.server.count('pending:'), 1);
      expect(rig.server.count('log:'), 0);
      expect(rig.server.count('hidden:'), 0);

      // Beside it, what waits: a tap goes there.
      await tester.tap(
        find.descendant(
          of: find.byType(AppSideColumn),
          matching: find.text('Posts to review'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Progress!'), findsOneWidget);
      expect(find.text('Leela').hitTestable(), findsNothing);
    });

    testWidgets('a member on a moderators\' page is told so, with no call', (
      tester,
    ) async {
      final rig = _rig(role: pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
      await rig.pump(
        tester,
        location: '${AppRouter.communityPath(kRigCommunityId)}/moderation-log',
        width: 360,
      );
      expect(find.text('Only moderators can do that.'), findsOneWidget);
      expect(rig.server.count('log:'), 0);
    });

    testWidgets('the community could not be read: Retry reads it', (
      tester,
    ) async {
      final rig = _rig()..server.getError = const NetworkException('offline');
      await rig.pump(
        tester,
        location: AppRouter.communityMembersPath(kRigCommunityId),
        width: 360,
      );
      rig.server.getError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Member 1'), findsOneWidget);
    });

    testWidgets('the community page says how much waits', (tester) async {
      final rig = _rig();
      rig.server
        ..requests = [_request('r1', 'Leela')]
        ..pending = [_pending('901', 'One'), _pending('902', 'Two')];
      await rig.pump(
        tester,
        location: AppRouter.communityPath(kRigCommunityId),
        width: 360,
      );
      await tester.tap(find.text('Manage, 3'));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.communityRequestsPath(kRigCommunityId));

      await tester.tap(find.bySemanticsLabel('Approve Leela'));
      await tester.pumpAndSettle();
      rig.server.requests = [];
      rig.router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Manage, 2'), findsOneWidget);
    });
  });

  group('requests', () {
    Future<CommunitiesTabletRig> open(WidgetTester tester) async {
      final rig = _rig()
        ..server.requests = [_request('r1', 'Leela'), _request('r2', 'Arjun')];
      await rig.pump(
        tester,
        location: AppRouter.communityRequestsPath(kRigCommunityId),
        width: 360,
      );
      return rig;
    }

    testWidgets('Approve and Decline send their action, take the row out and '
        'lower the number', (tester) async {
      final rig = await open(tester);
      await tester.tap(find.bySemanticsLabel('Approve Leela'));
      await tester.pumpAndSettle();
      expect(find.text('Leela is now a member.'), findsOneWidget);
      expect(_tabs(tester).first, 'Requests, 1');
      await tester.tap(find.bySemanticsLabel('Decline Arjun'));
      await tester.pumpAndSettle();
      expect(rig.server.actions, [
        pb.MemberRoleAction.MEMBER_ROLE_ACTION_APPROVE_REQUEST,
        pb.MemberRoleAction.MEMBER_ROLE_ACTION_DECLINE_REQUEST,
      ]);
      expect(find.text('No requests'), findsOneWidget);
      expect(_tabs(tester).first, 'Requests');
    });

    testWidgets('a refusal keeps the row and says why', (tester) async {
      final rig = await open(tester);
      rig.server.actError = CommunityForbiddenException(
        CommunityForbiddenReason.notModerator,
      );
      await tester.tap(find.bySemanticsLabel('Approve Leela'));
      await tester.pumpAndSettle();
      expect(find.text('Only moderators can do that.'), findsOneWidget);
      expect(find.text('Leela'), findsOneWidget);
    });
  });

  group('posts to review', () {
    Future<CommunitiesTabletRig> open(
      WidgetTester tester, {
      double width = 1440,
    }) async {
      final rig = _rig()
        ..server.pending = [
          _pending('901', 'First'),
          pb.PendingCommunityPost(
            postId: '902',
            text: 'Second',
            mediaCount: 2,
            isQuote: true,
          ),
        ];
      await rig.pump(
        tester,
        location: AppRouter.communityPendingPostsPath(kRigCommunityId),
        width: width,
      );
      return rig;
    }

    testWidgets('who wrote it, what it says and carries; an account that is '
        'gone opens nothing', (tester) async {
      await open(tester, width: 360);
      expect(find.textContaining('Writer 901'), findsOneWidget);
      expect(find.textContaining('Unavailable account'), findsOneWidget);
      expect(find.text('Quote, 2 photos or videos'), findsOneWidget);
      // No keys on a phone.
      expect(find.text('A'), findsNothing);
    });

    testWidgets('A approves and D declines the first post', (tester) async {
      final rig = await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pumpAndSettle();
      expect(
        rig.server.calls,
        containsAllInOrder(['approve:901', 'decline:902']),
      );
      expect(find.text('Nothing to review'), findsOneWidget);
    });

    testWidgets('a key held down answers one post, not every post', (
      tester,
    ) async {
      final rig = await open(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
      await tester.pump();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyD);
      await tester.pumpAndSettle();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
      expect(rig.server.count('decline:'), 1);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('the keys do nothing on another tab', (tester) async {
      final rig = await open(tester);
      await tapCommunityTab(tester, 'Members');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pumpAndSettle();
      expect(rig.server.count('approve:'), 0);
    });

    testWidgets('a refusal keeps the post and says why', (tester) async {
      final rig = await open(tester, width: 360);
      rig.server.actError = const NetworkException('offline');
      await tester.tap(_pill('Approve').first);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(find.textContaining('No connection'), findsOneWidget);
    });
  });

  group('hidden', () {
    Future<CommunitiesTabletRig> open(WidgetTester tester) async {
      final rig = _rig();
      rig.server.hidden = [
        pb.HiddenCommunityPost(
          postId: '903',
          hiddenAt: _ago(const Duration(hours: 3)),
          hiddenBy: FakeCommunitiesServer.person('m1', 'mo', 'Mo').user,
          reason: 'Rule 1, Be kind',
        ),
        pb.HiddenCommunityPost(
          postId: '904',
          isReply: true,
          hiddenByDeleted: true,
        ),
      ];
      when(() => rig.posts.getPost('903')).thenAnswer(
        (_) async => posts.PostView(
          post: posts.Post(
            postId: '903',
            text: 'Buy my easel',
            author: FakeCommunitiesServer.person('d', 'dev', 'Dev').user,
          ),
        ),
      );
      when(() => rig.posts.getPost('904'))
          .thenThrow(const NotFoundException('gone'));
      await rig.pump(
        tester,
        location: '${AppRouter.communityPath(kRigCommunityId)}/hidden-posts',
        width: 360,
      );
      return rig;
    }

    testWidgets('the post, who hid it and why; a gone post says so', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Buy my easel'), findsOneWidget);
      expect(
        find.textContaining('Hidden by Mo: Rule 1, Be kind'),
        findsOneWidget,
      );
      expect(find.text('This post is no longer available.'), findsOneWidget);
      expect(
        find.textContaining('Reply hidden by a deleted account'),
        findsOneWidget,
      );
    });

    testWidgets('a post that could not be read says so and is read again', (
      tester,
    ) async {
      final rig = _rig();
      rig.server.hidden = [pb.HiddenCommunityPost(postId: '903')];
      var offline = true;
      when(() => rig.posts.getPost('903')).thenAnswer((_) async {
        if (offline) throw const NetworkException('offline');
        return posts.PostView(
          post: posts.Post(postId: '903', text: 'Buy my easel'),
        );
      });
      await rig.pump(
        tester,
        location: '${AppRouter.communityPath(kRigCommunityId)}/hidden-posts',
        width: 360,
      );
      expect(find.text("Couldn't load this post."), findsOneWidget);
      expect(_pill('Restore'), findsOneWidget, reason: 'it still restores');

      offline = false;
      await tester.fling(
        find.text("Couldn't load this post."),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('Buy my easel'), findsOneWidget);
    });

    testWidgets('Restore takes the post out; a failure keeps it', (
      tester,
    ) async {
      final rig = await open(tester);
      rig.server.actError = const NetworkException('offline');
      await tester.tap(_pill('Restore').first);
      await tester.pumpAndSettle();
      expect(find.text('Buy my easel'), findsOneWidget);
      rig.server.actError = null;
      await tester.tap(_pill('Restore').first);
      await tester.pumpAndSettle();
      expect(find.text('Buy my easel'), findsNothing);
      expect(find.text('Restored to the community.'), findsOneWidget);
    });
  });

  group('members', () {
    Future<CommunitiesTabletRig> open(
      WidgetTester tester, {
      pb.CommunityRole role = _moderator,
      void Function(FakeCommunitiesServer)? given,
    }) async {
      final rig = _rig(role: role);
      given?.call(rig.server);
      await rig.pump(
        tester,
        location: AppRouter.communityMembersPath(kRigCommunityId),
        width: 360,
      );
      return rig;
    }

    Future<void> act(WidgetTester tester, String handle, String what) async {
      await tester.tap(find.byTooltip('Actions for @$handle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(what));
      await tester.pumpAndSettle();
    }

    testWidgets('who runs it first, once each; a menu only where one may act', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Moderators'), findsOneWidget);
      expect(find.text('Members, 3'), findsOneWidget);
      expect(find.text('Olivia'), findsOneWidget);
      expect(find.text('Owner'), findsOneWidget);
      expect(find.byTooltip('Actions for @olivia'), findsNothing);
      expect(find.byTooltip('Actions for @mo'), findsNothing);
      expect(find.byTooltip('Actions for @member1'), findsOneWidget);
    });

    testWidgets('Ban asks why, sends it and takes the row out', (tester) async {
      final rig = await open(tester);
      await act(tester, 'member1', 'Ban from community');
      expect(find.text('Ban @member1?'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppFilterPill, 'Rule 1, Be kind'));
      await tester.pump();
      await tester.tap(_pill('Ban'));
      await tester.pumpAndSettle();
      expect(rig.server.actions, [pb.MemberRoleAction.MEMBER_ROLE_ACTION_BAN]);
      expect(rig.server.reasons, ['Rule 1, Be kind']);
      expect(find.text('Banned @member1.'), findsOneWidget);
      expect(find.text('Member 1'), findsNothing);
    });

    testWidgets('a failed Remove puts the row back and says why', (
      tester,
    ) async {
      final rig = await open(tester);
      rig.server.actError = const NetworkException('offline');
      await act(tester, 'member1', 'Remove from community');
      await tester.tap(_pill('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Member 1'), findsOneWidget);
      expect(find.textContaining('No connection'), findsOneWidget);
    });

    testWidgets('Cancel sends nothing', (tester) async {
      final rig = await open(tester);
      await act(tester, 'member1', 'Ban from community');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(rig.server.count('role:'), 0);
    });

    testWidgets('Make moderator: the community is read again and they stand '
        'with the moderators', (tester) async {
      final rig = await open(tester, role: _owner);
      await act(tester, 'member1', 'Make moderator');
      rig.server.moderators = [
        ...rig.server.moderators,
        FakeCommunitiesServer.person('p1', 'member1', 'Member 1'),
      ];
      await tester.tap(_pill('Make moderator'));
      await tester.pumpAndSettle();
      expect(find.text('@member1 is now a moderator.'), findsOneWidget);
      expect(find.text('Member 1'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Member 1')).dy,
        lessThan(tester.getTopLeft(find.textContaining('Members, ')).dy),
      );
    });

    testWidgets('Make owner: the viewer loses the owner\'s menus', (
      tester,
    ) async {
      final rig = await open(tester, role: _owner);
      await act(tester, 'mo', 'Make owner');
      rig.server.viewerRole = _moderator;
      await tester.tap(_pill('Make owner'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Actions for @mo'), findsNothing);
    });

    testWidgets('Banned lists the banned; Unban takes one out', (tester) async {
      final rig = await open(
        tester,
        given: (server) => server.banned = [
          pb.CommunityMember(
            role: pb.CommunityRole.COMMUNITY_ROLE_BANNED,
            user: FakeCommunitiesServer.person('b1', 'spammer', 'Free Pens'),
          ),
        ],
      );
      await _chip(tester, 'Banned');
      expect(find.text('Free Pens'), findsOneWidget);
      expect(find.text('Olivia'), findsNothing);
      await act(tester, 'spammer', 'Unban');
      await tester.tap(_pill('Unban'));
      await tester.pumpAndSettle();
      expect(rig.server.actions, [
        pb.MemberRoleAction.MEMBER_ROLE_ACTION_UNBAN,
      ]);
      expect(find.text('No one is banned'), findsOneWidget);
    });

    testWidgets('New this week shows only them', (tester) async {
      await open(tester);
      await _chip(tester, 'New this week');
      expect(find.text('No one joined this week'), findsOneWidget);
    });
  });

  group('log', () {
    pb.ModerationLogEntry entry(
      int seq,
      pb.ModerationLogAction action, {
      String postId = '',
      String? who,
      String reason = '',
      Duration ago = Duration.zero,
    }) => pb.ModerationLogEntry(
      seq: Int64(seq),
      at: _ago(ago),
      action: action,
      actor: FakeCommunitiesServer.person('m1', 'mo', 'Mo').user,
      target: who == null
          ? null
          : FakeCommunitiesServer.person(who, who, who.toUpperCase()).user,
      postId: postId,
      reason: reason,
    );
    const hide = pb.ModerationLogAction.MODERATION_LOG_ACTION_HIDE;
    const restore = pb.ModerationLogAction.MODERATION_LOG_ACTION_RESTORE;
    const ban = pb.ModerationLogAction.MODERATION_LOG_ACTION_BAN;
    const edit = pb.ModerationLogAction.MODERATION_LOG_ACTION_EDIT;

    Future<CommunitiesTabletRig> open(
      WidgetTester tester,
      List<pb.ModerationLogEntry> entries,
    ) async {
      final rig = _rig()..server.logEntries = entries;
      await rig.pump(
        tester,
        location: '${AppRouter.communityPath(kRigCommunityId)}/moderation-log',
        width: 360,
      );
      return rig;
    }

    Finder sentence(String text) => find.text(text, findRichText: true);

    testWidgets('sentences under their day with the reason; a filter keeps '
        'its kind', (tester) async {
      await open(tester, [
        entry(9, hide, postId: '901', reason: 'Rule 1, Be kind'),
        entry(8, edit, ago: const Duration(days: 40)),
      ]);
      expect(find.text('Today'), findsOneWidget);
      expect(sentence('Mo hid a post'), findsOneWidget);
      expect(find.text('Rule 1, Be kind'), findsOneWidget);
      expect(sentence('Mo edited the community'), findsOneWidget);
      await _chip(tester, 'Settings');
      expect(sentence('Mo hid a post'), findsNothing);
      expect(find.text('Today'), findsNothing);
      await _chip(tester, 'People');
      expect(find.text('Nothing here yet'), findsOneWidget);
    });

    testWidgets('Restore and Unban undo from the line, once', (tester) async {
      final rig = await open(tester, [
        entry(9, hide, postId: '901'),
        entry(8, ban, who: 'zed'),
      ]);
      await tester.tap(_pill('Restore'));
      await tester.pumpAndSettle();
      await tester.tap(_pill('Unban'));
      await tester.pumpAndSettle();
      expect(rig.server.calls, contains('restore:901'));
      expect(rig.server.actions, [
        pb.MemberRoleAction.MEMBER_ROLE_ACTION_UNBAN,
      ]);
      expect(find.text('Undone'), findsNWidgets(2));
      expect(_pill('Restore'), findsNothing);
      expect(_pill('Unban'), findsNothing);
    });

    testWidgets('what was undone later has no way back', (tester) async {
      await open(tester, [
        entry(9, restore, postId: '901'),
        entry(8, hide, postId: '901'),
        entry(
          7,
          pb.ModerationLogAction.MODERATION_LOG_ACTION_UNBAN,
          who: 'zed',
        ),
        entry(6, ban, who: 'zed'),
      ]);
      expect(_pill('Restore'), findsNothing);
      expect(_pill('Unban'), findsNothing);
    });

    testWidgets('a failed Restore keeps the button and says why', (
      tester,
    ) async {
      final rig = await open(tester, [entry(9, hide, postId: '901')]);
      rig.server.actError = const NetworkException('offline');
      await tester.tap(_pill('Restore'));
      await tester.pumpAndSettle();
      expect(_pill('Restore'), findsOneWidget);
      expect(find.textContaining('No connection'), findsOneWidget);
    });
  });
}
