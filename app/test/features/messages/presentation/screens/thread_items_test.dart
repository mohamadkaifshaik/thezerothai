import 'package:dzeroth/features/messages/presentation/thread_items.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/messaging_fixtures.dart';

void main() {
  // The messages end at noon, so that the ones a few minutes apart are of one
  // day whatever time it is when this runs.
  final noon = kMsgBase.toLocal().copyWith(
    day: kMsgBase.toLocal().day - 1,
    hour: 12,
    minute: 0,
  );
  final sinceNoon = kMsgBase.difference(noon).inSeconds;
  pb.Message at(int n, {required int secondsAgo, bool fromSelf = false}) =>
      msg(n, secondsAgo: sinceNoon + secondsAgo, fromSelf: fromSelf);

  List<String> shape(List<ThreadItem> items) => [
    for (final item in items)
      switch (item) {
        MessageItem(:final firstOfGroup, :final lastOfGroup, :final message) =>
          '${message.fromSelf ? 'me' : 'peer'}'
              '${firstOfGroup ? ' first' : ''}${lastOfGroup ? ' last' : ''}',
        DaySeparatorItem() => 'day',
        EncryptedMessageItem() ||
        SystemLineItem() ||
        OwnDeviceAlertItem() ||
        EncryptionNoteItem() ||
        UnreadableUnsentItem() ||
        PlaintextBoundaryItem() => throw StateError('unused'),
      },
  ];

  test('no messages, no rows', () {
    expect(buildThreadItems(const []), isEmpty);
  });

  test(
    'rows are newest first; a day separator sits above its first message',
    () {
      final items = buildThreadItems([
        at(2, secondsAgo: 0),
        at(1, secondsAgo: 10),
      ]);

      // Reversed list: index 0 is the newest, the separator is the last row.
      expect((items.first as MessageItem).message.id, hexId(2));
      expect(items.last, isA<DaySeparatorItem>());
      expect(items, hasLength(3));
    },
  );

  test('grouped by sender; the newest of a group shows the time', () {
    final items = buildThreadItems([
      at(4, fromSelf: true, secondsAgo: 0),
      at(3, secondsAgo: 5),
      at(2, secondsAgo: 10),
      at(1, secondsAgo: 15),
    ]);

    expect(shape(items), [
      'me first last',
      'peer last',
      'peer',
      'peer first',
      'day',
    ]);
  });

  test('more than five minutes apart starts a new run', () {
    final items = buildThreadItems([
      at(3, secondsAgo: 0),
      at(2, secondsAgo: 301),
      at(1, secondsAgo: 601),
    ]);

    expect(shape(items), ['peer first last', 'peer last', 'peer first', 'day']);
  });

  test('a new day starts a new group and a separator, even for one sender', () {
    const twoDays = 2 * 24 * 3600;
    final items = buildThreadItems([
      at(2, secondsAgo: 0),
      at(1, secondsAgo: twoDays),
    ]);

    expect(shape(items), ['peer first last', 'day', 'peer first last', 'day']);
  });

  test('keys are stable and unique', () {
    final items = buildThreadItems(msgs(1, 30));

    expect({for (final i in items) i.key}, hasLength(items.length));
    expect(items.first.key, 'message-${hexId(30)}');
    expect(buildThreadItems(msgs(1, 30)).first.key, items.first.key);
  });

  group('formatDaySeparator', () {
    test('Today, Yesterday, then a date', () {
      final now = DateTime(
        kMsgBase.toLocal().year,
        kMsgBase.toLocal().month,
        kMsgBase.toLocal().day,
        12,
      );
      DateTime day(int back) => DateTime(now.year, now.month, now.day - back);

      expect(formatDaySeparator(day(0), now), 'Today');
      expect(formatDaySeparator(day(1), now), 'Yesterday');
      expect(formatDaySeparator(day(2), now), isNot('Yesterday'));
      expect(formatDaySeparator(day(2), now), isNot('Today'));
    });

    test('another year spells the year, the same year does not', () {
      final year = kMsgBase.toLocal().year;
      final now = DateTime(year, 6, 15, 12);

      expect(
        formatDaySeparator(DateTime(year - 1, 3, 4), now),
        contains('${year - 1}'),
      );
      expect(
        formatDaySeparator(DateTime(year, 3, 4), now),
        isNot(contains('$year')),
      );
    });
  });
}
