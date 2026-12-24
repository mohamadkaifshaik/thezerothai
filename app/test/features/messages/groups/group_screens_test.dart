import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/message_controls.dart';
import 'package:dzeroth/features/messages/domain/message_replies.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../support/fakes/scheduled_flags.dart';

import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_sender_colors.dart';
import 'package:dzeroth/features/messages/presentation/thread/newest_button.dart';
import 'package:dzeroth/features/messages/presentation/thread/thread_skeleton.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_reactions.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show ReactionSummary;
import 'package:dzeroth/features/messages/groups/presentation/group_inbox_row.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart'
    show GroupMessageLocalState;
import 'package:dzeroth/features/messages/presentation/widgets/inbox_chat_row.dart';
import 'package:dzeroth/features/messages/groups/presentation/new_group_screen.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import 'fake_group_chats.dart';

void main() {
  late FakeGroupChats chats;

  setUp(() => chats = FakeGroupChats());

  group('GroupInboxRow', () {
    final now = DateTime(2026, 12, 12, 15);
    Future<void> pumpRow(
      WidgetTester tester,
      pb.Group group, {
      GroupLocalPreview? local,
      String? Function(String)? nameOf,
      VoidCallback? onTap,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupInboxRow(
            group: group,
            ownUserId: kOwnId,
            now: now,
            local: local,
            nameOf: nameOf,
            onTap: onTap,
          ),
        ),
      ),
    );

    testWidgets('the last sender, the time and the unread pill; no lock, '
        'no member count', (tester) async {
      var taps = 0;
      await pumpRow(
        tester,
        aGroup(
          name: 'Trip',
          unread: 3,
          snippet: 'See you at 6',
          encrypted: true,
          lastAt: DateTime(2026, 12, 12, 10, 42),
        )..encryption = GroupEncryption.GROUP_ENCRYPTION_NONE,
        nameOf: (id) => id == 'u-ada' ? 'Ada' : null,
        onTap: () => taps++,
      );
      expect(find.text('Trip'), findsOneWidget);
      expect(find.text('Ada: See you at 6'), findsOneWidget);
      expect(find.textContaining('10:42'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.byKey(InboxChatRow.unreadBadgeKey), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.textContaining('members'), findsNothing);
      await tester.tap(find.text('Trip'));
      expect(taps, 1);
    });

    testWidgets('an encrypted group shows this device\'s decrypted copy', (
      tester,
    ) async {
      final at = DateTime(2026, 12, 11, 9);
      await pumpRow(
        tester,
        aGroup(encrypted: true, lastAt: at)..lastSenderId = kOwnId,
        local: GroupLocalPreview(
          createdAt: at,
          state: GroupMessageLocalState.visible,
          text: 'on my way',
          mine: true,
        ),
      );
      expect(find.text('You: on my way'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
    });

    testWidgets('without a current local copy: "Encrypted message"', (
      tester,
    ) async {
      await pumpRow(
        tester,
        aGroup(encrypted: true, lastAt: DateTime(2026, 12, 12, 9)),
        local: GroupLocalPreview(
          createdAt: DateTime(2026, 12, 1),
          state: GroupMessageLocalState.visible,
          text: 'stale',
          mine: false,
        ),
      );
      expect(find.textContaining(kGroupEncryptedPlaceholder), findsOneWidget);
      expect(find.textContaining('stale'), findsNothing);
    });

    testWidgets('a muted group shows the muted marker', (tester) async {
      await pumpRow(tester, aGroup()..callerMuted = true);
      expect(find.byKey(InboxChatRow.mutedMarkerKey), findsOneWidget);
    });

    testWidgets('settings lines read as sentences', (tester) async {
      final g = aGroup();
      String line(GroupEventKind kind) => groupSystemLine(
        g,
        pb.GroupMessage(senderId: 'u-ada', event: kind),
        ownUserId: kOwnId,
      );
      expect(
        line(GroupEventKind.GROUP_EVENT_KIND_DESCRIPTION_CHANGED),
        'Ada changed the group description',
      );
      expect(
        line(GroupEventKind.GROUP_EVENT_KIND_INFO_LOCKED),
        'Ada allowed only admins to edit group info',
      );
      g.lastEvent = GroupEventKind.GROUP_EVENT_KIND_INFO_UNLOCKED;
      g.lastSenderId = 'u-ada';
      expect(
        groupInboxSnippet(g, ownUserId: kOwnId, senderName: 'Ada'),
        'Ada changed the group settings',
      );
      expect(
        line(GroupEventKind.GROUP_EVENT_KIND_PLAN_CHANGED),
        "Ada changed the group's plan",
      );
      g.lastEvent = GroupEventKind.GROUP_EVENT_KIND_PLAN_CHANGED;
      expect(
        groupInboxSnippet(g, ownUserId: kOwnId, senderName: 'Ada'),
        'Ada changed the plan',
      );
      expect(groupInboxSnippet(g, ownUserId: kOwnId), 'Plan changed');
    });
  });

  group('GroupListCubit', () {
    test('pages, and keeps encrypted groups\' local previews', () async {
      chats
        ..pageSize = 1
        ..groups.addAll([
          aGroup(id: 'a' * 32, encrypted: true),
          aGroup(id: 'b' * 32),
        ])
        ..locals['a' * 32] = GroupLocalPreview(
          createdAt: DateTime(2026),
          state: GroupMessageLocalState.visible,
          text: 'hi',
          mine: false,
        );
      final cubit = GroupListCubit(chats);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.groups.map((g) => g.id), ['a' * 32]);
      expect(cubit.state.previews.keys, ['a' * 32]);
      expect(cubit.state.hasMore, isTrue);
      await cubit.loadMore();
      expect(cubit.state.groups.map((g) => g.id), ['a' * 32, 'b' * 32]);
      expect(cubit.state.hasMore, isFalse);
      expect(chats.calls, ['list', 'list 1']);
    });

    test('refresh merges page 1 into the loaded pages (audit M12)', () async {
      chats
        ..pageSize = 1
        ..groups.addAll([aGroup(id: 'a' * 32), aGroup(id: 'b' * 32)]);
      final cubit = GroupListCubit(chats);
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.loadMore();
      expect(cubit.state.groups.map((g) => g.id), ['a' * 32, 'b' * 32]);
      // b gets a message and moves to the top; page 1 is now [b].
      chats.groups
        ..removeWhere((g) => g.id == 'b' * 32)
        ..insert(0, aGroup(id: 'b' * 32));
      await cubit.refresh();
      expect(cubit.state.groups.map((g) => g.id), ['b' * 32, 'a' * 32]);
      expect(cubit.state.hasMore, isFalse);
    });

    test('a failed load keeps its error', () async {
      chats.failNext = const NetworkException('offline');
      final cubit = GroupListCubit(chats);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.error, isNotNull);
    });
  });

  group('NewGroupScreen', () {
    Future<List<pb.Group>> pumpNew(
      WidgetTester tester, {
      List<String>? picked,
    }) async {
      final created = <pb.Group>[];
      await tester.pumpWidget(
        MaterialApp(
          home: NewGroupScreen(
            chats: chats,
            pickPeople: (context, {exclude = const {}, max = 31}) async =>
                picked,
            onCreated: created.add,
            onCancel: () {},
          ),
        ),
      );
      return created;
    }

    AppPillButton createButton(WidgetTester tester) => tester
        .widget<AppPillButton>(find.widgetWithText(AppPillButton, 'Create'));

    testWidgets('Create needs a name and at least one person', (tester) async {
      final created = await pumpNew(tester, picked: ['u-ada', 'u-sam']);
      expect(createButton(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'Trip');
      await tester.pump();
      expect(createButton(tester).onPressed, isNull);

      await tester.tap(find.text('Add people'));
      await tester.pumpAndSettle();
      expect(find.text('2 people added'), findsOneWidget);
      expect(createButton(tester).onPressed, isNotNull);

      await tester.tap(find.text('Create'));
      // The spinner stays until the route is replaced: no settle.
      await tester.pump();
      await tester.pump();
      expect(chats.calls, ['create Trip u-ada,u-sam']);
      expect(created.single.name, 'Trip');
    });

    testWidgets('says whether the group will be encrypted', (tester) async {
      chats.encrypts = true;
      await pumpNew(tester);
      expect(find.textContaining('End-to-end encrypted'), findsOneWidget);
    });

    testWidgets('plaintext note when this device cannot encrypt', (
      tester,
    ) async {
      await pumpNew(tester);
      expect(find.text(kGroupPlainNote), findsOneWidget);
    });

    testWidgets('e2ee_required without encryption: note and no Create', (
      tester,
    ) async {
      chats.blocksCreate = true;
      await pumpNew(tester, picked: ['u-ada']);
      expect(find.text(kGroupCreateNeedsEncryption), findsOneWidget);
      expect(find.text(kGroupPlainNote), findsNothing);
      await tester.enterText(find.byType(TextField), 'Trip');
      await tester.tap(find.text('Add people'));
      await tester.pumpAndSettle();
      expect(createButton(tester).onPressed, isNull);
      expect(chats.calls, isEmpty);
    });

    testWidgets('a refused create shows the error and allows a retry', (
      tester,
    ) async {
      chats.failNext = const GroupCryptoException(
        GroupCryptoFailure.memberHasNoDevice,
        'u-ada',
      );
      final created = await pumpNew(tester, picked: ['u-ada']);
      await tester.enterText(find.byType(TextField), 'Trip');
      await tester.tap(find.text('Add people'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(created, isEmpty);
      expect(
        find.text(
          groupErrorMessage(
            chats.failNext ??
                const GroupCryptoException(
                  GroupCryptoFailure.memberHasNoDevice,
                  'u-ada',
                ),
          ),
        ),
        findsOneWidget,
      );
      expect(createButton(tester).onPressed, isNotNull);
    });
  });

  testWidgets('no avatar has the colour of the page', (tester) async {
    for (final brightness in Brightness.values) {
      final theme = buildAppTheme(brightness: brightness);
      await tester.pumpWidget(Theme(data: theme, child: const SizedBox()));
      final context = tester.element(find.byType(SizedBox));
      for (var i = 0; i < 40; i++) {
        expect(
          InboxChatRow.avatarTint(context, 'Chat $i'),
          isNot(theme.scaffoldBackgroundColor),
        );
      }
    }
  });

  group('GroupThreadScreen', () {
    Future<GroupThreadCubit> pumpThread(
      WidgetTester tester,
      GroupThread thread, {
      DateTime? now,
    }) async {
      chats.thread = thread;
      final cubit = GroupThreadCubit(chats, kGroupId);
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit..load(),
            child: GroupThreadScreen(
              ownUserId: kOwnId,
              onOpenInfo: () {},
              onBack: () {},
              now: () => now ?? DateTime.now(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return cubit;
    }

    testWidgets('the header: avatar, name, members and the lock; it and the '
        'button open the info, the arrow goes back', (tester) async {
      chats.thread = GroupThread(
        group: aGroup(name: 'Trip', encrypted: true),
        items: [textItem('m1', 'hi')],
      );
      final cubit = GroupThreadCubit(chats, kGroupId);
      addTearDown(cubit.close);
      final went = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: GroupThreadScreen(
              ownUserId: kOwnId,
              onOpenInfo: () => went.add('info'),
              onBack: () => went.add('back'),
            ),
          ),
        ),
      );
      // Bubble shapes while it loads, and a way back.
      expect(find.byType(ThreadSkeleton), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      expect(went, ['back']);

      await cubit.load();
      await tester.pumpAndSettle();
      expect(find.byType(ThreadSkeleton), findsNothing);
      expect(find.text('3 members · encrypted'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Trip, 3 members, End-to-end encrypted, Group info',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Trip'));
      await tester.tap(find.byTooltip(kGroupInfoTitle));
      expect(went, ['back', 'info', 'info']);
    });

    testWidgets(
      'a quote of a message no page holds: its text, or gone, or to be '
      'found; one that runs out goes',
      (tester) async {
        final now = DateTime.now();
        GroupThreadItem reply(String id, String to) => GroupThreadItem(
          message: textItem(id, '', at: now).message,
          kind: GroupItemKind.text,
          text: 'reply $id',
          replyToMessageId: to,
        );
        GroupThreadItem original(String id, String text, {DateTime? until}) =>
            GroupThreadItem(
              message: textItem(id, '', from: 'u-sam').message,
              kind: GroupItemKind.text,
              text: text,
              expiresAt: until,
            );
        await pumpThread(
          tester,
          GroupThread(
            group: aGroup(encrypted: true),
            items: [
              reply('r1', 'o1'),
              reply('r2', 'o2'),
              reply('r3', 'o3'),
              reply('r4', 'o4'),
            ],
            originals: {
              'o1': original('o1', 'from the vault'),
              'o2': null,
              'o3': original(
                'o3',
                'short-lived',
                until: now.subtract(const Duration(seconds: 1)),
              ),
            },
          ),
        );
        Finder quoteOf(String id) => find.descendant(
          of: find.byKey(ValueKey('bubble-$id')),
          matching: find.byType(BubbleQuoteBlock),
        );
        List<String> lines(String id) => [
          for (final t in tester.widgetList<Text>(
            find.descendant(of: quoteOf(id), matching: find.byType(Text)),
          ))
            t.data!,
        ];
        bool opens(String id) =>
            tester.widget<BubbleQuoteBlock>(quoteOf(id)).onTap != null;

        expect(lines('r1'), ['Sam', 'from the vault']);
        expect(opens('r1'), isTrue);
        expect(lines('r2'), [kReplyOriginal, kReplyOriginalGone]);
        expect(opens('r2'), isFalse);
        expect(lines('r4'), [kGroupReplyEarlier, kGroupReplyNotLoaded]);
        expect(opens('r4'), isTrue);

        expect(lines('r3'), [kReplyOriginal, kReplyOriginalGone]);
      },
    );

    testWidgets('a timer line reads as a sentence; run-out messages go', (
      tester,
    ) async {
      final now = DateTime.now();
      final timer = GroupThreadItem(
        message:
            textItem(
                't1',
                '',
                at: now.subtract(const Duration(minutes: 5)),
              ).message
              ..encrypted = true
              ..controlMessage = true,
        kind: GroupItemKind.system,
        timerSeconds: 86400,
      );
      GroupThreadItem expiring(String id, String text, Duration left) {
        final base = textItem(
          id,
          text,
          at: now.subtract(const Duration(minutes: 1)),
        );
        return GroupThreadItem(
          message: base.message,
          kind: GroupItemKind.text,
          text: text,
          expiresAt: now.add(left),
        );
      }

      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(encrypted: true),
          items: [
            timer,
            expiring('m1', 'gone already', const Duration(seconds: -1)),
            expiring('m2', 'still here', const Duration(hours: 1)),
          ],
        ),
      );
      await tester.pump();
      expect(
        find.text('Ada set disappearing messages to 24 hours'),
        findsOneWidget,
      );
      expect(find.text('gone already'), findsNothing);
      expect(find.text('still here'), findsOneWidget);
    });

    testWidgets('shows messages, system lines and unsent rows; marks read', (
      tester,
    ) async {
      final g = aGroup(unread: 2);
      await pumpThread(
        tester,
        GroupThread(
          group: g,
          items: [
            GroupThreadItem(
              message: pb.GroupMessage(
                id: 'm0',
                senderId: kOwnId,
                event: GroupEventKind.GROUP_EVENT_KIND_CREATED,
                createdAt: Timestamp.fromDateTime(DateTime.now()),
              ),
              kind: GroupItemKind.system,
            ),
            textItem('m1', 'hello all'),
            GroupThreadItem(
              message: pb.GroupMessage(
                id: 'm2',
                senderId: 'u-sam',
                createdAt: Timestamp.fromDateTime(DateTime.now()),
              ),
              kind: GroupItemKind.unsent,
            ),
          ],
        ),
      );

      expect(find.text('Trip'), findsOneWidget);
      expect(find.text('hello all'), findsOneWidget);
      expect(find.text(kGroupMessageUnsent), findsOneWidget);
      expect(chats.calls, contains('read $kGroupId'));
    });

    testWidgets('sends from the composer', (tester) async {
      await pumpThread(tester, GroupThread(group: aGroup(), items: const []));
      await tester.enterText(find.byType(TextField), 'on my way');
      // Send turns on with the next frame (empty text can't be sent).
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('send on my way'));
    });

    testWidgets('Enter sends on desktop and the web; Shift+Enter does not', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await pumpThread(tester, GroupThread(group: aGroup(), items: const []));
      await tester.showKeyboard(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'line one');
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(chats.calls.where((c) => c.startsWith('send')), isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chats.calls, contains('send line one'));
    });

    testWidgets('near the limit the counter shows; over it Send is off', (
      tester,
    ) async {
      await pumpThread(tester, GroupThread(group: aGroup(), items: const []));
      await tester.enterText(find.byType(TextField), 'a' * 270);
      await tester.pump();
      expect(find.text('10'), findsOneWidget);
      IconButton send() =>
          tester.widget<IconButton>(find.byKey(MessageInputBar.sendKey));
      expect(send().onPressed, isNotNull);

      await tester.enterText(find.byType(TextField), 'a' * 281);
      await tester.pump();
      expect(find.text('-1'), findsOneWidget);
      expect(send().onPressed, isNull);
    });

    testWidgets('own message: edit within 15 minutes, delete after', (
      tester,
    ) async {
      final sent = DateTime.now().subtract(const Duration(hours: 1));
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(),
          items: [textItem('m1', 'typo', from: kOwnId, at: sent)],
        ),
        now: sent.add(const Duration(minutes: 5)),
      );
      await tester.longPress(find.text('typo'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text(kMessageDeleteForEveryoneLabel), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'fixed');
      // Send turns on with the next frame (empty text can't be sent).
      await tester.pump();
      await tester.tap(find.byTooltip('Save edit'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('edit m1 fixed'));
    });

    testWidgets(
      'an edit: the focus, nothing to save unchanged, and once the 15 '
      'minutes end the text stays with the reason',
      (tester) async {
        final sent = DateTime.now().subtract(const Duration(hours: 1));
        var now = sent.add(const Duration(minutes: 14));
        chats.thread = GroupThread(
          group: aGroup(),
          items: [textItem('m1', 'typo', from: kOwnId, at: sent)],
        );
        final cubit = GroupThreadCubit(chats, kGroupId);
        addTearDown(cubit.close);
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(
              value: cubit..load(),
              child: GroupThreadScreen(
                ownUserId: kOwnId,
                onOpenInfo: () {},
                onBack: () {},
                now: () => now,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.longPress(find.text('typo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(kMessageEditLabel));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final send = find.byKey(MessageInputBar.sendKey);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        expect(tester.widget<IconButton>(send).onPressed, isNull);

        await tester.enterText(field, 'fixed');
        await tester.pump();
        now = sent.add(const Duration(minutes: 15));
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(chats.calls, isNot(contains('edit m1 fixed')));
        expect(find.text(kMessageEditTooLateText), findsOneWidget);
        expect(tester.widget<TextField>(field).controller!.text, 'fixed');
      },
    );

    testWidgets('past the window only deleting is offered for own messages', (
      tester,
    ) async {
      final sent = DateTime.now().subtract(const Duration(hours: 1));
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(),
          items: [textItem('m1', 'old', from: kOwnId, at: sent)],
        ),
        now: sent.add(const Duration(minutes: 20)),
      );
      await tester.longPress(find.text('old'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsNothing);
      await tester.tap(find.text(kMessageDeleteForEveryoneLabel));
      await tester.pumpAndSettle();
      // It asks first: nothing is sent until confirmed.
      expect(find.text('Delete for everyone?'), findsOneWidget);
      expect(chats.calls, isNot(contains('unsend m1')));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('unsend m1'));
    });

    testWidgets("others' messages offer Reply and Copy only", (tester) async {
      await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: [textItem('m1', 'hi')]),
      );
      await tester.longPress(find.text('hi'));
      await tester.pumpAndSettle();
      expect(find.text('Reply'), findsOneWidget);
      expect(find.text(kMessageCopyLabel), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text(kMessageDeleteForEveryoneLabel), findsNothing);
    });

    testWidgets('an own deleted message offers nothing', (tester) async {
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(encrypted: true),
          items: [
            GroupThreadItem(
              message: textItem('m1', '', from: kOwnId).message,
              kind: GroupItemKind.unsent,
            ),
          ],
        ),
      );
      await tester.longPress(find.byKey(const ValueKey('bubble-m1')));
      await tester.pumpAndSettle();
      expect(find.byType(ReactionQuickBar), findsNothing);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('a run shows the sender name once, in their colour', (
      tester,
    ) async {
      final t = DateTime.now();
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(),
          items: [
            textItem('m1', 'one', at: t),
            textItem('m2', 'two', at: t.add(const Duration(seconds: 5))),
            textItem(
              'm3',
              'three',
              from: 'u-sam',
              at: t.add(const Duration(seconds: 9)),
            ),
          ],
        ),
      );
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('Sam'), findsOneWidget);
      final ada = tester.widget<Text>(find.text('Ada'));
      expect(
        ada.style?.color,
        kGroupSenderColorsLight[groupSenderColorIndex('u-ada')],
      );
    });

    testWidgets('a reply quote names the original and replies send its id', (
      tester,
    ) async {
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(),
          items: [
            textItem('m1', 'dinner at 8?'),
            GroupThreadItem(
              message: textItem('m2', 'yes', from: 'u-sam').message,
              kind: GroupItemKind.text,
              text: 'yes',
              replyToMessageId: 'm1',
            ),
          ],
        ),
      );
      expect(find.byKey(MessageBubble.quoteKey), findsOneWidget);
      expect(find.text('dinner at 8?'), findsNWidgets(2));
      await tester.tap(find.byKey(MessageBubble.quoteKey));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('yes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      expect(find.text('Replying to Sam'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'great');
      await tester.pump();
      await tester.tap(find.byKey(MessageInputBar.sendKey));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('send great reply:m2'));
    });

    testWidgets('the unread divider sits above the first unread message', (
      tester,
    ) async {
      final t = DateTime.now();
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(unread: 2),
          items: [
            textItem('m1', 'read', at: t),
            textItem('m2', 'new one', at: t.add(const Duration(minutes: 1))),
            textItem('m3', 'new two', at: t.add(const Duration(minutes: 2))),
          ],
        ),
      );
      expect(find.byKey(GroupThreadScreen.unreadKey), findsOneWidget);
      expect(find.text('2 unread messages'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('a new message keeps the rows already on screen', (
      tester,
    ) async {
      final t = DateTime.now();
      final first = GroupThread(
        group: aGroup(),
        items: [textItem('m1', 'older', at: t)],
      );
      final cubit = await pumpThread(tester, first);
      final before = tester.element(find.text('older'));
      chats.refreshed = GroupThread(
        group: aGroup(),
        items: [
          textItem('m1', 'older', at: t),
          textItem('m2', 'newer', at: t.add(const Duration(minutes: 1))),
        ],
      );
      await cubit.refresh();
      await tester.pumpAndSettle();
      expect(find.text('newer'), findsOneWidget);
      expect(identical(tester.element(find.text('older')), before), isTrue);
    });

    testWidgets('swiping a bubble to the side starts a reply', (tester) async {
      await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: [textItem('m1', 'hi')]),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('hi')),
      );
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Replying to Ada'), findsOneWidget);
    });

    testWidgets('a mouse, and R on a focused message, start a reply; Escape '
        'leaves it', (tester) async {
      await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: [textItem('m1', 'hi')]),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('hi')));
      await tester.pump();
      await tester.tap(find.byKey(MessageBubble.replyKey));
      await tester.pumpAndSettle();
      expect(find.text('Replying to Ada'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Replying to Ada'), findsNothing);

      Focus.of(tester.element(find.text('hi'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pumpAndSettle();
      expect(find.text('Replying to Ada'), findsOneWidget);
      await mouse.removePointer();
    });

    testWidgets('a short swipe does not reply', (tester) async {
      await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: [textItem('m1', 'hi')]),
      );
      await tester.drag(find.text('hi'), const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('Replying to'), findsNothing);
    });

    testWidgets('pushes are coalesced into one refresh; null reopens', (
      tester,
    ) async {
      final g = aGroup();
      final cubit = await pumpThread(
        tester,
        GroupThread(group: g, items: [textItem('m1', 'hi')]),
      );
      chats.calls.clear();
      chats.refreshed = GroupThread(
        group: g,
        items: [textItem('m1', 'hi'), textItem('m2', 'there')],
      );
      cubit
        ..onPush()
        ..onPush()
        ..onPush();
      await tester.pump(kGroupRefreshCoalesce);
      await tester.pumpAndSettle();
      expect(chats.calls.where((c) => c == 'refresh'), hasLength(1));
      expect(chats.calls, contains('read $kGroupId'));
      expect(chats.calls, isNot(contains('open $kGroupId')));
      expect(find.text('there'), findsOneWidget);

      chats.calls.clear();
      chats.refreshed = null;
      cubit.onPush();
      await tester.pump(kGroupRefreshCoalesce);
      await tester.pumpAndSettle();
      expect(chats.calls, containsAllInOrder(['refresh', 'open $kGroupId']));
    });

    testWidgets('encrypted: reaction pills toggle; the sheet offers emoji', (
      tester,
    ) async {
      final g = aGroup(encrypted: true);
      await pumpThread(
        tester,
        GroupThread(
          group: g,
          items: [
            textItem('m1', 'dinner?').withReactions(const [
              ReactionSummary(emoji: '👍', count: 2, mine: true),
            ]),
          ],
        ),
      );
      expect(find.byKey(ReactionChips.chipsKey), findsOneWidget);
      await tester.tap(find.text('👍'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('react m1 -'));
      await tester.longPress(find.text('dinner?'));
      await tester.pumpAndSettle();
      expect(find.byKey(ReactionQuickBar.barKey), findsOneWidget);
      await tester.tap(find.text('😂'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('react m1 😂'));
    });

    testWidgets('a plaintext group offers no reactions', (tester) async {
      await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: [textItem('m1', 'hi')]),
      );
      await tester.longPress(find.text('hi'));
      await tester.pumpAndSettle();
      expect(find.byKey(ReactionQuickBar.barKey), findsNothing);
    });

    testWidgets('scrolling up loads the older page', (tester) async {
      final t = DateTime.now().subtract(const Duration(hours: 1));
      final newest = [
        for (var i = 0; i < 40; i++)
          textItem('n$i', 'newer $i', at: t.add(Duration(minutes: i))),
      ];
      chats.olderPages['p2'] = GroupPage(
        items: [
          textItem('o1', 'oldest', at: t.subtract(const Duration(days: 1))),
        ],
      );
      final cubit = await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: newest, nextPageToken: 'p2'),
      );
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 4000),
        4000,
      );
      await tester.pumpAndSettle();
      expect(chats.calls, contains('older p2'));
      expect(cubit.state.thread!.items.first.id, 'o1');
      expect(cubit.state.thread!.nextPageToken, '');
      expect(find.byKey(NewestButton.buttonKey), findsOneWidget);
    });

    testWidgets('scrolled up, new messages do not move the text; the button '
        'counts those of others and goes to them', (tester) async {
      final t = DateTime.now().subtract(const Duration(hours: 1));
      List<GroupThreadItem> first(int n) => [
        for (var i = 0; i < n; i++)
          textItem(
            'n$i',
            'message $i',
            at: t.add(Duration(seconds: i)),
            from: i == 41 ? kOwnId : 'u-ada',
          ),
      ];
      final cubit = await pumpThread(
        tester,
        GroupThread(group: aGroup(), items: first(40)),
      );
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Jump to newest'), findsOneWidget);
      final read = find.text('message 28');
      final at = tester.getRect(read);

      chats.refreshed = GroupThread(group: aGroup(), items: first(43));
      await cubit.refresh();
      await tester.pumpAndSettle();
      expect(tester.getRect(read), at);
      expect(find.byTooltip('2 new messages'), findsOneWidget);

      await tester.tap(find.byKey(NewestButton.buttonKey));
      await tester.pumpAndSettle();
      expect(find.text('message 42'), findsOneWidget);
      expect(find.byKey(NewestButton.buttonKey), findsNothing);
    });

    testWidgets('an encrypted group waiting for its welcome cannot send', (
      tester,
    ) async {
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(encrypted: true),
          items: const [],
          joined: false,
        ),
      );
      expect(find.text(kGroupWaitingForWelcome), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    });

    testWidgets('an encrypted group with an unknown device cannot send', (
      tester,
    ) async {
      await pumpThread(
        tester,
        GroupThread(
          group: aGroup(encrypted: true),
          items: const [],
          trust: untrusted(),
        ),
      );
      expect(find.text(kGroupUntrusted), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    });

    testWidgets('a failed send shows a notice and keeps the text', (
      tester,
    ) async {
      await pumpThread(tester, GroupThread(group: aGroup(), items: const []));
      chats.failNext = const GroupCryptoException(
        GroupCryptoFailure.unavailable,
      );
      await tester.enterText(find.byType(TextField), 'draft');
      // Send turns on with the next frame (empty text can't be sent).
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('draft'), findsOneWidget);
    });
  });

  group('GroupInfoScreen', () {
    Future<List<String>> pumpInfo(
      WidgetTester tester,
      pb.Group g, {
      Set<String> flags = const {},
    }) async {
      // A tall phone: the whole info page fits without scrolling.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      chats.thread = GroupThread(group: g, items: const []);
      final cubit = GroupThreadCubit(chats, kGroupId);
      addTearDown(cubit.close);
      final left = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags(flags),
            child: BlocProvider.value(
              value: cubit..load(),
              child: GroupInfoScreen(
                ownUserId: kOwnId,
                onBack: () {},
                onLeft: () => left.add('left'),
                pickPeople: (context, {exclude = const {}, max = 31}) async => [
                  'u-new',
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return left;
    }

    testWidgets('lists members; an admin adds people and removes a member', (
      tester,
    ) async {
      await pumpInfo(tester, aGroup());
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('Group · 3 members'), findsOneWidget);
      expect(find.text('3 of 32 members'), findsOneWidget);

      await tester.tap(find.text('Add people'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('add u-new'));

      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove Ada'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('remove u-ada'));
    });

    testWidgets('a member who is not an admin cannot add people', (
      tester,
    ) async {
      await pumpInfo(tester, aGroup(admin: false));
      expect(find.text('Add people'), findsNothing);
    });

    testWidgets('leaving asks first, then goes back to the inbox', (
      tester,
    ) async {
      final left = await pumpInfo(tester, aGroup());
      await tester.scrollUntilVisible(find.text('Leave group'), 100);
      await tester.tap(find.text('Leave group'));
      await tester.pumpAndSettle();
      expect(find.text('Leave group?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('leave $kOwnId'));
      expect(left, ['left']);
    });

    testWidgets('mute is the caller\'s own switch and shows at once', (
      tester,
    ) async {
      await pumpInfo(tester, aGroup(admin: false));
      expect(find.byKey(GroupInfoScreen.adminsOnlyKey), findsNothing);
      await tester.tap(find.byKey(GroupInfoScreen.muteKey));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('settings muted=true'));
      final tile = tester.widget<SettingsRow>(
        find.byKey(GroupInfoScreen.muteKey),
      );
      expect(tile.toggled, isTrue);
    });

    testWidgets('an admin locks group info and sets the description', (
      tester,
    ) async {
      await pumpInfo(tester, aGroup());
      await tester.tap(find.byKey(GroupInfoScreen.adminsOnlyKey));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('settings adminsOnly=true'));

      await tester.tap(find.text(kGroupAddDescription));
      await tester.pumpAndSettle();
      expect(find.text(kGroupDescriptionServerNote), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '  Beach day  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('settings description=Beach day'));
      expect(find.text('Beach day'), findsOneWidget);
    });

    testWidgets('while info is admins-only a member cannot edit it', (
      tester,
    ) async {
      await pumpInfo(
        tester,
        aGroup(admin: false)
          ..infoAdminsOnly = true
          ..description = 'Rules',
      );
      expect(find.byTooltip('Rename group'), findsNothing);
      expect(find.text(kGroupAddDescription), findsNothing);
      await tester.tap(find.text('Rules'));
      await tester.pumpAndSettle();
      expect(find.text('Group description'), findsNothing);
    });

    testWidgets('a big group gets member search', (tester) async {
      final g = aGroup();
      for (var i = 0; i < 8; i++) {
        g.members.add(member('u-$i', name: 'Person $i'));
      }
      await pumpInfo(tester, g);
      await tester.enterText(find.byKey(GroupInfoScreen.searchKey), 'ada');
      await tester.pumpAndSettle();
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('Person 3'), findsNothing);
      await tester.enterText(find.byKey(GroupInfoScreen.searchKey), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text(kGroupNoMemberMatch), findsOneWidget);
    });

    testWidgets('an encrypted group opens its device view', (tester) async {
      final g = aGroup(encrypted: true);
      g.members[1].deviceIds.addAll(['d1', 'd2']);
      g.members[1].rejoinDeviceIds.add('d2');
      await pumpInfo(tester, g);
      await tester.tap(find.byKey(GroupInfoScreen.securityKey));
      await tester.pumpAndSettle();
      expect(
        find.text('2 devices · 1 waiting to be added again'),
        findsOneWidget,
      );
      expect(find.text('No device in the group yet'), findsWidgets);
    });

    testWidgets('an encrypted group sets its disappearing timer', (
      tester,
    ) async {
      await pumpInfo(tester, aGroup(encrypted: true));
      expect(find.text('Off'), findsOneWidget);
      await tester.tap(find.byKey(GroupInfoScreen.timerKey));
      await tester.pumpAndSettle();
      expect(find.text(kGroupTimerNote), findsOneWidget);
      expect(find.byKey(const ValueKey('message-timer-3600')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('message-timer-604800')));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('timer 604800'));
      expect(find.text('7 days'), findsOneWidget);
    });

    testWidgets('an encrypted group is given one hour, with the flag', (
      tester,
    ) async {
      await pumpInfo(
        tester,
        aGroup(encrypted: true),
        flags: {kFeatureTimerChoices},
      );
      await tester.tap(find.byKey(GroupInfoScreen.timerKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('message-timer-3600')));
      await tester.pumpAndSettle();
      expect(chats.calls, contains('timer 3600'));
      expect(find.text('1 hour'), findsOneWidget);
    });

    testWidgets('a plaintext group has no timer row', (tester) async {
      await pumpInfo(tester, aGroup());
      expect(find.byKey(GroupInfoScreen.timerKey), findsNothing);
    });

    testWidgets('the encryption note follows the group', (tester) async {
      await pumpInfo(tester, aGroup(encrypted: true));
      expect(find.text(kGroupEncryptedNote), findsOneWidget);
    });
  });
}
