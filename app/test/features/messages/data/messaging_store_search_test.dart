import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/domain/message_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../support/fixtures/messaging_fixtures.dart';

void main() {
  late AppDatabase db;
  late MessagingStore store;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = MessagingStore(db);
  });
  tearDown(() => db.close());

  Future<void> seed(String id, {List<String> texts = const ['hello']}) async {
    await store.applyThreadColdOpen(
      id,
      items: [
        for (var i = 0; i < texts.length; i++)
          msg(
            id.codeUnitAt(0) * 10 + i,
            conversationId: id,
            secondsAgo: i,
            text: texts[i],
          ),
      ],
      conversation: conv(id),
      sinceToken: 's',
      nextPageToken: 'older-$id',
      session: store.session,
    );
  }

  Future<List<ConversationHits>> search(String q, {String? only}) async {
    final corpus = await store.readSearchCorpus(conversationId: only);
    return searchMessages(
      conversations: corpus.conversations,
      messagesByConversation: corpus.messages,
      query: q,
    );
  }

  test('searches every cached conversation, or just one', () async {
    await seed('a', texts: ['hello a']);
    await seed('b', texts: ['hello b']);
    expect((await search('hello')).length, 2);
    expect((await search('hello', only: 'a')).single.conversation.id, 'a');
  });

  test('orphan messages (header removed) are never returned', () async {
    await seed('a');
    await store.removeConversationEntry('a');
    expect(await search('hello'), isEmpty);
  });

  test('a conversation the caller blocked stops matching at once', () async {
    await seed('a');
    expect(await search('hello'), isNotEmpty);
    await store.markConversationReadOnly('a', session: store.session);
    expect(await search('hello'), isEmpty);
  });

  test('a conversation removed with everything is not searched', () async {
    await seed('a');
    await store.removeConversation('a');
    expect(await search('hello'), isEmpty);
  });

  test('a message deleted for me is not found again when the server '
      'sends it once more', () async {
    final both = [
      msg(1, conversationId: 'a', text: 'hello one'),
      msg(2, conversationId: 'a', text: 'hello two'),
    ];
    Future<void> open() => store.applyThreadColdOpen(
      'a',
      items: both,
      conversation: conv('a'),
      sinceToken: 's',
      nextPageToken: '',
      session: store.session,
    );
    await open();
    await store.hideMessage('a', hexId(1), session: store.session);
    await open(); // the server keeps it: it was deleted on this device only
    final hits = (await search('hello')).single.hits;
    expect(hits.map((h) => h.message.id), [hexId(2)]);
  });

  test('a message whose timer ran out is not found', () async {
    final now = DateTime.now().toUtc();
    ts.Timestamp at(Duration d) => ts.Timestamp.fromDateTime(now.add(d));
    await store.applyThreadColdOpen(
      'a',
      items: [
        msg(1, conversationId: 'a', text: 'hello gone')
          ..expiresAt = at(const Duration(minutes: -1)),
        msg(2, conversationId: 'a', text: 'hello still here')
          ..expiresAt = at(const Duration(hours: 1)),
      ],
      conversation: conv('a'),
      sinceToken: 's',
      nextPageToken: '',
      session: store.session,
    );
    final hits = (await search('hello')).single.hits;
    expect(hits.map((h) => h.message.id), [hexId(2)]);
  });

  test('sign-out (clearAll) leaves nothing to search', () async {
    await seed('a');
    expect(await search('hello'), isNotEmpty);
    await db.clearAll();
    expect(await search('hello'), isEmpty);
  });

  test('the cache holds at most 200 messages per conversation', () async {
    await seed('a', texts: List.filled(1, 'x'));
    for (var i = 0; i < 6; i++) {
      await store.applyThreadRefresh(
        'a',
        items: msgs(1 + i * 50, 50 + i * 50, conversationId: 'a'),
        sinceToken: 's$i',
        session: store.session,
      );
    }
    final corpus = await store.readSearchCorpus(conversationId: 'a');
    expect(corpus.messages['a']!.length, lessThanOrEqualTo(200));
  });
}
