import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_feed_items.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_sender_colors.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import 'fake_group_chats.dart';

GroupThreadItem system(String id, DateTime at) => GroupThreadItem(
  message: pb.GroupMessage(
    id: id,
    senderId: 'u-ada',
    event: GroupEventKind.GROUP_EVENT_KIND_MEMBERS_ADDED,
    createdAt: Timestamp.fromDateTime(at),
  ),
  kind: GroupItemKind.system,
);

void main() {
  // Relative to today, never a fixed date (test/guards/fixed_date_guard).
  final now = DateTime.now();
  final t = DateTime(now.year, now.month, now.day, 9);

  List<GroupFeedMessage> messages(List<GroupFeedRow> rows) =>
      rows.whereType<GroupFeedMessage>().toList().reversed.toList();

  test('runs: one sender, one day, within the gap, no system line', () {
    final rows = buildGroupFeed([
      textItem('a1', 'x', at: t),
      textItem('a2', 'x', at: t.add(const Duration(minutes: 1))),
      textItem('b1', 'x', from: 'u-sam', at: t.add(const Duration(minutes: 2))),
      textItem(
        'b2',
        'x',
        from: 'u-sam',
        at: t.add(const Duration(minutes: 30)),
      ),
      system('s1', t.add(const Duration(minutes: 31))),
      textItem(
        'b3',
        'x',
        from: 'u-sam',
        at: t.add(const Duration(minutes: 32)),
      ),
    ]);
    final m = messages(rows);
    expect([for (final r in m) r.firstOfRun], [true, false, true, true, true]);
    expect([for (final r in m) r.lastOfRun], [false, true, true, true, true]);
    expect(rows.whereType<GroupFeedSystem>(), hasLength(1));
  });

  test('a day separator above each day, newest row first', () {
    final rows = buildGroupFeed([
      textItem('a1', 'x', at: t),
      textItem('a2', 'x', at: t.add(const Duration(days: 1))),
    ], historyComplete: false);
    expect(rows.first, isA<GroupFeedMessage>());
    expect(rows.whereType<GroupFeedDay>(), hasLength(2));
    expect(rows.whereType<GroupFeedEncryptionNote>(), isEmpty);
    final m = messages(rows);
    expect(m[0].lastOfRun, isTrue);
    expect(m[1].firstOfRun, isTrue);
  });

  test('the encryption note tops a complete history', () {
    final rows = buildGroupFeed([textItem('a1', 'x', at: t)], encrypted: true);
    expect(rows.last, isA<GroupFeedEncryptionNote>());
    expect((rows.last as GroupFeedEncryptionNote).encrypted, isTrue);
  });

  test('the unread divider splits a run and skips own messages', () {
    final items = [
      textItem('a1', 'x', at: t),
      textItem('a2', 'x', at: t.add(const Duration(seconds: 10))),
      textItem('me', 'x', from: kOwnId, at: t.add(const Duration(seconds: 20))),
      textItem('a3', 'x', at: t.add(const Duration(seconds: 30))),
    ];
    final anchor = groupUnreadAnchor(items, 2);
    expect(anchor, 'a2');
    final rows = buildGroupFeed(items, unreadFromId: anchor, unreadCount: 2);
    final i = rows.indexWhere((r) => r is GroupFeedUnread);
    final above = rows[i + 1] as GroupFeedMessage;
    final below = rows[i - 1] as GroupFeedMessage;
    expect(above.item.id, 'a1');
    expect(above.lastOfRun, isTrue);
    expect(below.item.id, 'a2');
    expect(below.firstOfRun, isTrue);
    expect(groupUnreadAnchor(items, 0), isNull);
  });

  test('sender colours are stable per user id', () {
    expect(groupSenderColorIndex('u-ada'), groupSenderColorIndex('u-ada'));
    final spread = {
      for (var i = 0; i < 64; i++) groupSenderColorIndex('user-$i'),
    };
    expect(spread.length, greaterThan(5));
    expect(kGroupSenderColorsDark, hasLength(kGroupSenderColorsLight.length));
  });

  test('a refresh keeps the older pages loaded below the newest one', () {
    final g = aGroup();
    final previous = GroupThread(
      group: g,
      items: [
        textItem('o1', 'x', at: t),
        textItem('n1', 'x', at: t.add(const Duration(hours: 1))),
      ],
      nextPageToken: 'p3',
    );
    final fresh = GroupThread(
      group: g,
      items: [
        textItem('n1', 'x', at: t.add(const Duration(hours: 1))),
        textItem('n2', 'x', at: t.add(const Duration(hours: 2))),
      ],
      nextPageToken: 'p2',
    );
    final merged = keepOlderPages(previous, fresh);
    expect([for (final i in merged.items) i.id], ['o1', 'n1', 'n2']);
    expect(merged.nextPageToken, 'p3');
    expect(keepOlderPages(null, fresh), same(fresh));
  });
}
