import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart'
    show GroupMessageLocalState;
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/presentation/inbox_items.dart';
import 'package:dzeroth/features/messages/presentation/widgets/inbox_controls.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/shared/format/relative_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/fixtures/messaging_fixtures.dart';
import '../groups/fake_group_chats.dart';

/// The unified inbox's list rules: one list sorted by last activity, paging
/// that never reorders, and filters that narrow in place.
void main() {
  pb.Group grp(String id, int minutesAgo, {int unread = 0, String? name}) =>
      aGroup(
        id: id * 32,
        name: name ?? 'Group $id',
        unread: unread,
        lastAt: kMsgBase.subtract(Duration(minutes: minutesAgo)),
      );
  List<String> keys(List<InboxItem> items) => [
    for (final i in items)
      switch (i) {
        ConversationInboxItem(:final conversation) => 'c:${conversation.id}',
        GroupInboxItem(:final group) => 'g:${group.id[0]}',
      },
  ];

  group('mergeInbox', () {
    test('chats and groups interleave by last activity, newest first', () {
      final items = mergeInbox(
        conversations: [
          conv('1', minutesAgo: 1, snippet: 'a'),
          conv('3', minutesAgo: 30, snippet: 'b'),
        ],
        conversationsHaveMore: false,
        groups: [grp('a', 10), grp('b', 60)],
        groupsHaveMore: false,
      );
      expect(keys(items), ['c:1', 'g:a', 'c:3', 'g:b']);
    });

    test('pinned rows come first, then by time', () {
      final items = mergeInbox(
        conversations: [conv('1', minutesAgo: 1, snippet: 'a')],
        conversationsHaveMore: false,
        groups: [
          grp('a', 10),
          grp('b', 60)..settings = pb.ChatSettings(pinned: true),
        ],
        groupsHaveMore: false,
        organized: true,
      );
      expect(keys(items), ['g:b', 'c:1', 'g:a']);
      expect(items.first.pinned, isTrue);
    });

    group('organized', () {
      List<String> merged({
        bool organized = true,
        bool archive = false,
        String query = '',
        bool more = false,
      }) => keys(
        mergeInbox(
          conversations: [
            conv('1', minutesAgo: 1, snippet: 'a'),
            conv('2', minutesAgo: 5, snippet: 'b')
              ..settings = pb.ChatSettings(archived: true),
            conv('3', minutesAgo: 900, snippet: 'c')
              ..settings = pb.ChatSettings(pinned: true),
          ],
          conversationsHaveMore: more,
          groups: [
            grp('a', 10),
            grp('b', 20)..settings = pb.ChatSettings(archived: true),
          ],
          groupsHaveMore: false,
          organized: organized,
          archive: archive,
          query: query,
        ),
      );

      test('the archive and the inbox share nothing; off, nothing is hidden '
          'or pinned', () {
        expect(merged(), ['c:3', 'c:1', 'g:a']);
        expect(merged(archive: true), ['c:2', 'g:b']);
        expect(merged(organized: false), ['c:1', 'c:2', 'g:a', 'g:b', 'c:3']);
      });

      test('a name searched in the inbox finds archived chats too', () {
        expect(merged(query: 'peer 2'), ['c:2']);
        expect(merged(query: 'group b'), ['g:b']);
        expect(merged(archive: true, query: 'peer 1'), isEmpty);
      });

      test('a pinned chat from further down does not let older groups in '
          'early', () {
        expect(merged(more: true), ['c:3', 'c:1']);
      });
    });

    test('while chats have more pages, older groups wait (no reorder as '
        'pages arrive)', () {
      final chats = [conv('1', minutesAgo: 1, snippet: 'a')];
      final groups = [grp('a', 0), grp('b', 90)];
      expect(
        keys(
          mergeInbox(
            conversations: chats,
            conversationsHaveMore: true,
            groups: groups,
            groupsHaveMore: false,
          ),
        ),
        ['g:a', 'c:1'],
      );
      // The next page brings a chat older than group a, newer than b.
      expect(
        keys(
          mergeInbox(
            conversations: [
              ...chats,
              conv('2', minutesAgo: 50, snippet: 'b'),
            ],
            conversationsHaveMore: false,
            groups: groups,
            groupsHaveMore: false,
          ),
        ),
        ['g:a', 'c:1', 'c:2', 'g:b'],
      );
    });

    test('while groups have more pages, older chats wait', () {
      final items = mergeInbox(
        conversations: [
          conv('1', minutesAgo: 1, snippet: 'a'),
          conv('2', minutesAgo: 90, snippet: 'b'),
        ],
        conversationsHaveMore: false,
        groups: [grp('a', 10)],
        groupsHaveMore: true,
      );
      expect(keys(items), ['c:1', 'g:a']);
    });

    test('Groups keeps only groups, and chat paging holds nothing back', () {
      final items = mergeInbox(
        conversations: [conv('1', minutesAgo: 1, snippet: 'a')],
        conversationsHaveMore: true,
        groups: [grp('a', 0), grp('b', 90)],
        groupsHaveMore: false,
        filter: InboxFilter.groups,
      );
      expect(keys(items), ['g:a', 'g:b']);
    });

    test('Unread keeps unread chats and groups in the same order', () {
      final items = mergeInbox(
        conversations: [
          conv('1', minutesAgo: 1, snippet: 'a', unread: 1),
          conv('2', minutesAgo: 20, snippet: 'b'),
        ],
        conversationsHaveMore: false,
        groups: [grp('a', 10, unread: 4), grp('b', 30)],
        groupsHaveMore: false,
        filter: InboxFilter.unread,
      );
      expect(keys(items), ['c:1', 'g:a']);
    });

    test('the search matches group names and peer names or @handles', () {
      List<String> search(String q) => keys(
        mergeInbox(
          conversations: [conv('1', minutesAgo: 1, snippet: 'a')],
          conversationsHaveMore: false,
          groups: [grp('a', 10, name: 'Weekend trip')],
          groupsHaveMore: false,
          query: q,
        ),
      );
      expect(search('TRIP'), ['g:a']);
      expect(search('peer 1'), ['c:1']);
      expect(search('@peer1'), ['c:1']);
      expect(search('nobody'), isEmpty);
    });
  });

  group('groupInboxSnippet', () {
    final at = DateTime.utc(2026, 12, 12, 10);
    pb.Group g({
      GroupEventKind event = GroupEventKind.GROUP_EVENT_KIND_TEXT,
      String sender = 'u-ada',
      bool encrypted = false,
      String snippet = 'See you at 6',
    }) => aGroup(encrypted: encrypted, snippet: snippet)
      ..lastEvent = event
      ..lastSenderId = sender
      ..lastMessageAt = Timestamp.fromDateTime(at);

    test('a sender prefix, "You" for own messages, none when unknown', () {
      expect(
        groupInboxSnippet(g(), ownUserId: kOwnId, senderName: 'Alex'),
        'Alex: See you at 6',
      );
      expect(
        groupInboxSnippet(g(sender: kOwnId), ownUserId: kOwnId),
        'You: See you at 6',
      );
      expect(groupInboxSnippet(g(), ownUserId: kOwnId), 'See you at 6');
    });

    test('events read as the latest event, never a member count', () {
      expect(
        groupInboxSnippet(
          g(event: GroupEventKind.GROUP_EVENT_KIND_CREATED, sender: kOwnId),
          ownUserId: kOwnId,
        ),
        'You created this group',
      );
      expect(
        groupInboxSnippet(
          g(event: GroupEventKind.GROUP_EVENT_KIND_RENAMED),
          ownUserId: kOwnId,
          senderName: 'Alex',
        ),
        'Alex renamed the group',
      );
    });

    test('encrypted: the local decrypted copy when current, else the '
        'placeholder; never a server plaintext', () {
      GroupLocalPreview local(DateTime t, GroupMessageLocalState s) =>
          GroupLocalPreview(createdAt: t, state: s, text: 'on my way');
      final enc = g(encrypted: true, snippet: '');
      expect(
        groupInboxSnippet(
          enc,
          ownUserId: kOwnId,
          senderName: 'Alex',
          local: local(at, GroupMessageLocalState.visible),
        ),
        'Alex: on my way',
      );
      expect(
        groupInboxSnippet(
          enc,
          ownUserId: kOwnId,
          senderName: 'Alex',
          local: local(
            at.subtract(const Duration(minutes: 1)),
            GroupMessageLocalState.visible,
          ),
        ),
        'Alex: $kGroupEncryptedPlaceholder',
      );
      expect(
        groupInboxSnippet(
          enc,
          ownUserId: kOwnId,
          local: local(at, GroupMessageLocalState.undecryptable),
        ),
        kGroupMessageUnreadable,
      );
    });
  });

  group('formatInboxTime', () {
    final now = DateTime(2026, 12, 12, 15);
    test('clock today, Yesterday, weekday this week, then a date', () {
      expect(
        formatInboxTime(DateTime(2026, 12, 12, 10, 42), now),
        matches(RegExp(r'^10:42\sAM$')),
      );
      expect(
        formatInboxTime(DateTime(2026, 12, 12, 10, 42), now, use24Hour: true),
        '10:42',
      );
      expect(formatInboxTime(DateTime(2026, 12, 11, 23), now), 'Yesterday');
      expect(formatInboxTime(DateTime(2026, 12, 8, 9), now), 'Tue');
      expect(formatInboxTime(DateTime(2026, 12, 4, 9), now), 'Dec 4');
      expect(formatInboxTime(DateTime(2025, 12, 4, 9), now), 'Dec 4, 2025');
    });

    test('spoken forms', () {
      expect(
        formatInboxTimeSpoken(DateTime(2026, 12, 11, 9), now),
        'yesterday',
      );
      expect(
        formatInboxTimeSpoken(DateTime(2026, 12, 8, 9), now),
        'on Tuesday',
      );
      expect(
        formatInboxTimeSpoken(DateTime(2026, 12, 4, 9), now),
        'on December 4',
      );
    });
  });
}
