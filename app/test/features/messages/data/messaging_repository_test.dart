import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;
import 'package:drift/native.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/network/rate_limit_hold.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/messages/data/message_outbox.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/presentation/bloc/message_composer_cubit.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/data/timer_thread_poller.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_gate.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/messaging_fixtures.dart';

const _svc = '/dzeroth.messaging.v1.MessagingService';
const _listConvs = '$_svc/ListConversations';
const _listMsgs = '$_svc/ListMessages';
const _send = '$_svc/SendMessage';
const _read = '$_svc/MarkConversationRead';
const _accept = '$_svc/AcceptMessageRequest';
const _delete = '$_svc/DeleteConversation';

void main() {
  late AppDatabase db;
  late MessagingStore store;
  late FakeTransport transport;
  late MessagingRepository repo;
  late MessagingFeatureGate gate;
  late RateLimitHold hold;
  late Duration clock;
  var flagOn = true;
  var disabledAsked = 0;

  late List<pb.ListConversationsRequest> convRequests;
  late List<pb.ListMessagesRequest> msgRequests;
  late List<Object> convAnswers;
  late List<Object> msgAnswers;
  Object? sendAnswer;
  Object? readAnswer;
  Completer<void>? convGate;

  setUp(() {
    flagOn = true;
    disabledAsked = 0;
    clock = Duration.zero;
    convRequests = [];
    msgRequests = [];
    convAnswers = [];
    msgAnswers = [];
    sendAnswer = null;
    readAnswer = null;
    convGate = null;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = MessagingStore(db);
    gate = MessagingFeatureGate(
      isMessagingEnabled: () => flagOn,
      onDisabledByServer: () => disabledAsked++,
    );
    hold = RateLimitHold(monotonic: () => clock);
    transport = FakeTransport((procedure, input) async {
      Object answer(List<Object> from) {
        final next = from.removeAt(0);
        if (next is Exception) throw next;
        return next;
      }

      switch (procedure) {
        case _listConvs:
          convRequests.add(input as pb.ListConversationsRequest);
          final g = convGate;
          if (g != null) await g.future;
          return answer(convAnswers);
        case _listMsgs:
          msgRequests.add(input as pb.ListMessagesRequest);
          return answer(msgAnswers);
        case _send:
          final a = sendAnswer;
          if (a is Exception) throw a;
          return a!;
        case _read:
          final a = readAnswer;
          if (a is Exception) throw a;
          return pb.MarkConversationReadResponse();
        case _accept:
          final a = readAnswer;
          if (a is Exception) throw a;
          return pb.AcceptMessageRequestResponse();
        case _delete:
          final a = readAnswer;
          if (a is Exception) throw a;
          return pb.DeleteConversationResponse();
      }
      throw StateError('unexpected $procedure');
    });
    repo = MessagingRepository(
      apiClient: ApiClient.withTransport(transport),
      store: store,
      gate: gate,
      rateLimitHold: hold,
    );
  });
  tearDown(() => db.close());

  pb.ListMessagesResponse thread(
    List<pb.Message> messages, {
    String since = 's1',
    String next = '',
    String gap = '',
    bool withConversation = true,
  }) {
    final r = pb.ListMessagesResponse(
      messages: messages,
      sinceToken: since,
      nextPageToken: next,
      gapPageToken: gap,
    );
    if (withConversation) r.conversation = conv('c1');
    return r;
  }

  group('threads', () {
    test(
      'first open sends no token and caches rows, header and tokens',
      () async {
        msgAnswers.add(thread(msgs(1, 3), next: 'older'));

        final snap = await repo.refreshThread('c1');

        expect(msgRequests.single.sinceToken, isEmpty);
        expect(msgRequests.single.pageToken, isEmpty);
        expect(snap.messages.map((m) => m.id), [hexId(3), hexId(2), hexId(1)]);
        expect(snap.conversation?.id, 'c1');
        expect(snap.sinceToken, 's1');
        expect(snap.olderPageToken, 'older');
        final cached = await repo.cachedThread('c1');
        expect(cached.messages, hasLength(3));
        expect(msgRequests, hasLength(1));
      },
    );

    test(
      'W7-27: a cold open is marked first-page and takes the header count '
      '(0 over a cached 3); a since refresh is not and keeps the cache',
      () async {
        await store.applyConversationsColdOpen(
          Folder.FOLDER_INBOX,
          items: [conv('c1', unread: 3)],
          sinceToken: 'x',
          nextPageToken: '',
          session: store.session,
        );
        msgAnswers.add(thread(msgs(1, 2)));

        final first = await repo.refreshThread('c1');

        expect(first.firstPageHeader, isTrue);
        expect(first.conversation?.unreadCount.toInt(), 0);

        // A since page has no header: nothing marks it, the cache is returned.
        await store.applyConversationsColdOpen(
          Folder.FOLDER_INBOX,
          items: [conv('c1', unread: 3)],
          sinceToken: 'x',
          nextPageToken: '',
          session: store.session,
        );
        msgAnswers.add(thread([msg(3)], since: 's2', withConversation: false));
        final since = await repo.refreshThread('c1');

        expect(since.firstPageHeader, isFalse);
        expect(since.conversation?.unreadCount.toInt(), 3);
        expect((await repo.cachedThread('c1')).firstPageHeader, isFalse);
      },
    );

    test(
      'W7-30: only the cold-open header sets the cached peer; a header on '
      'a since or older page ("Deleted account") never overwrites it',
      () async {
        final frozen = conv('c1')
          ..peer = common.AuthorSnapshot(
            userId: 'u-c1',
            handle: 'frozenhandle',
            displayName: 'Frozen Name',
            avatarUrl: 'https://example.test/frozen.png',
          );
        final placeholder = pb.Conversation(
          id: 'c1',
          peer: common.AuthorSnapshot(displayName: 'Deleted account'),
        );
        msgAnswers.add(
          pb.ListMessagesResponse(
            messages: msgs(1, 3),
            sinceToken: 's1',
            nextPageToken: 'older',
            conversation: frozen,
          ),
        );
        await repo.refreshThread('c1');

        msgAnswers.add(
          pb.ListMessagesResponse(
            messages: [msg(0, secondsAgo: 99)],
            conversation: placeholder,
          ),
        );
        await repo.loadOlderMessages('c1');
        msgAnswers.add(
          pb.ListMessagesResponse(
            messages: [msg(4, secondsAgo: 0)],
            sinceToken: 's2',
            conversation: placeholder,
          ),
        );
        final snap = await repo.refreshThread('c1');

        expect(snap.conversation?.peer.handle, 'frozenhandle');
        expect(snap.conversation?.peer.displayName, 'Frozen Name');
        expect(
          snap.conversation?.peer.avatarUrl,
          'https://example.test/frozen.png',
        );
      },
    );

    test('a since response with a duplicate id leaves one row', () async {
      msgAnswers.add(thread(msgs(1, 3)));
      await repo.refreshThread('c1');
      // The 5 s settle window returns 3 again, edited, plus a new 4.
      msgAnswers.add(
        thread(
          [msg(4, secondsAgo: 0), msg(3, secondsAgo: 5, text: 'edited')],
          since: 's2',
          withConversation: false,
        ),
      );

      final snap = await repo.refreshThread('c1');

      expect(msgRequests.last.sinceToken, 's1');
      expect(msgRequests.last.pageToken, isEmpty);
      expect(snap.messages.map((m) => m.id), [
        hexId(4),
        hexId(3),
        hexId(2),
        hexId(1),
      ]);
      expect(snap.messages.where((m) => m.id == hexId(3)), hasLength(1));
      expect(snap.sinceToken, 's2');
      // A since answer has no conversation: the cached header is kept.
      expect(snap.conversation?.id, 'c1');
    });

    test('a duplicate id inside one response is stored once', () async {
      msgAnswers.add(thread([msg(2), msg(2), msg(1, secondsAgo: 9)]));
      final snap = await repo.refreshThread('c1');
      expect(snap.messages, hasLength(2));
    });

    test('pollThread reports new messages only for ids not held', () async {
      msgAnswers.add(thread(msgs(1, 2)));
      expect((await repo.pollThread('c1')).newMessages, isTrue);
      msgAnswers.add(thread([msg(2)], since: 's2', withConversation: false));
      expect((await repo.pollThread('c1')).newMessages, isFalse);
      msgAnswers.add(thread([msg(3)], since: 's3', withConversation: false));
      expect((await repo.pollThread('c1')).newMessages, isTrue);
    });

    test('a full since page follows gap_page_token and writes once', () async {
      msgAnswers.add(thread(msgs(1, 2)));
      await repo.refreshThread('c1');
      msgAnswers
        ..add(
          thread(msgs(7, 8), since: 's2', gap: 'gap1', withConversation: false),
        )
        ..add(thread(msgs(5, 6), next: 'gap2', withConversation: false))
        ..add(thread(msgs(3, 4), withConversation: false));

      final snap = await repo.refreshThread('c1');

      expect(msgRequests.skip(1).map((r) => (r.sinceToken, r.pageToken)), [
        ('s1', ''),
        ('', 'gap1'),
        ('', 'gap2'),
      ]);
      expect(snap.messages, hasLength(8));
      expect(snap.sinceToken, 's2');
    });

    test(
      'a failure while filling the gap keeps the cache and since_token',
      () async {
        msgAnswers.add(thread(msgs(1, 2)));
        await repo.refreshThread('c1');
        msgAnswers
          ..add(
            thread(
              msgs(5, 6),
              since: 's2',
              gap: 'gap1',
              withConversation: false,
            ),
          )
          ..add(connect.ConnectException(connect.Code.unavailable, 'x'));

        await expectLater(
          repo.refreshThread('c1'),
          throwsA(isA<NetworkException>()),
        );

        final snap = await repo.cachedThread('c1');
        expect(snap.messages, hasLength(2));
        expect(snap.sinceToken, 's1');
      },
    );

    test('a gap too deep reloads the first page', () async {
      msgAnswers.add(thread(msgs(1, 2)));
      await repo.refreshThread('c1');
      msgAnswers.add(
        thread(msgs(50, 51), since: 's2', gap: 'g0', withConversation: false),
      );
      for (var i = 1; i <= kMaxGapPages; i++) {
        msgAnswers.add(thread(msgs(40 - i, 41 - i), next: 'g$i'));
      }
      msgAnswers.add(thread(msgs(60, 61), since: 'fresh'));

      final snap = await repo.refreshThread('c1');

      expect(snap.sinceToken, 'fresh');
      expect(snap.messages.map((m) => m.id), [hexId(61), hexId(60)]);
    });

    test(
      'a rejected since_token is dropped and one first open is sent',
      () async {
        msgAnswers.add(thread(msgs(1, 2)));
        await repo.refreshThread('c1');
        msgAnswers
          ..add(
            withDetail(
              connect.Code.invalidArgument,
              common.ErrorReason.ERROR_REASON_VALIDATION,
              metadata: {'field': 'since_token'},
            ),
          )
          ..add(thread(msgs(1, 3), since: 'new'));

        final snap = await repo.refreshThread('c1');

        expect(msgRequests.last.sinceToken, isEmpty);
        expect(msgRequests, hasLength(3));
        expect(snap.sinceToken, 'new');
      },
    );

    test(
      'older pages append below with their token; none when exhausted',
      () async {
        msgAnswers.add(thread(msgs(5, 6), next: 'p2'));
        await repo.refreshThread('c1');
        msgAnswers.add(thread(msgs(3, 4), next: '', withConversation: false));

        final snap = await repo.loadOlderMessages('c1');

        expect(msgRequests.last.pageToken, 'p2');
        expect(msgRequests.last.sinceToken, isEmpty);
        expect(snap.messages, hasLength(4));
        expect(snap.hasMore, isFalse);
        await repo.loadOlderMessages('c1');
        expect(msgRequests, hasLength(2));
      },
    );

    test('identical refreshes in flight share one call', () async {
      msgAnswers.add(thread(msgs(1, 2)));
      await Future.wait([repo.refreshThread('c1'), repo.refreshThread('c1')]);
      expect(msgRequests, hasLength(1));
    });
  });

  group('conversations', () {
    pb.ListConversationsResponse list(
      List<pb.Conversation> items, {
      String since = 's1',
      String next = '',
      int requests = 0,
    }) => pb.ListConversationsResponse(
      conversations: items,
      sinceToken: since,
      nextPageToken: next,
    )..requestCount = Int64(requests);

    test('an old refresh cannot read the replacement account inbox', () async {
      final pending = Completer<void>();
      convGate = pending;
      convAnswers.add(list([conv('old')]));
      final refresh = repo.refreshConversations(Folder.FOLDER_INBOX);
      await pumpEventQueue();
      expect(convRequests, hasLength(1));
      db.sessionEpoch.end();
      await store.applyConversationsColdOpen(
        Folder.FOLDER_INBOX,
        items: [conv('new')],
        sinceToken: 'replacement',
        nextPageToken: '',
        session: store.session,
      );
      pending.complete();
      final result = await refresh;
      expect(result.snapshot.conversations, isEmpty);
      expect(result.snapshot.sinceToken, isEmpty);
      final current = await store.readConversations(Folder.FOLDER_INBOX);
      expect(current.conversations.single.id, 'new');
      expect(current.sinceToken, 'replacement');
    });

    test(
      'a deleted conversation stays absent when an earlier refresh lands',
      () async {
        convAnswers.add(list([conv('a')]));
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        final pending = Completer<void>();
        convGate = pending;
        convAnswers.add(list([conv('a')], since: 'obsolete'));
        final refresh = repo.refreshConversations(Folder.FOLDER_INBOX);
        await pumpEventQueue();
        await repo.deleteConversation(
          idempotencyKey: 'delete',
          conversationId: 'a',
        );
        pending.complete();
        final result = await refresh;
        expect(result.snapshot.conversations, isEmpty);
        expect(result.snapshot.sinceToken, isNot('obsolete'));
        expect(await repo.cachedConversation('a'), isNull);
      },
    );

    test('first open caches the folder and returns request_count', () async {
      convAnswers.add(list([conv('a'), conv('b', minutesAgo: 5)], requests: 3));

      final result = await repo.refreshConversations(Folder.FOLDER_INBOX);

      expect(convRequests.single.folder, Folder.FOLDER_INBOX);
      expect(result.requestCount, 3);
      expect(result.snapshot.conversations.map((c) => c.id), ['a', 'b']);
      expect(
        (await repo.cachedConversations(Folder.FOLDER_REQUESTS)).conversations,
        isEmpty,
      );
    });

    test(
      'a since refresh merges by id and returns the INBOX request_count',
      () async {
        convAnswers.add(
          list([conv('a', minutesAgo: 5), conv('b', minutesAgo: 9)]),
        );
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        convAnswers.add(list([conv('b', unread: 2)], since: 's2'));

        final result = await repo.refreshConversations(Folder.FOLDER_INBOX);

        expect(convRequests.last.sinceToken, 's1');
        expect(result.requestCount, 0);
        expect(result.snapshot.conversations.map((c) => c.id), ['b', 'a']);
        expect(result.snapshot.conversations.first.unreadCount.toInt(), 2);
        expect(result.snapshot.sinceToken, 's2');
      },
    );

    test(
      'a full since page reloads the first page (no gap token exists)',
      () async {
        convAnswers.add(list([conv('a')]));
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        convAnswers
          ..add(
            list([
              for (var i = 0; i < 20; i++) conv('n$i', minutesAgo: i),
            ], since: 's2'),
          )
          ..add(list([conv('z')], since: 'fresh'));

        final result = await repo.refreshConversations(Folder.FOLDER_INBOX);

        expect(convRequests.map((r) => r.sinceToken), ['', 's1', '']);
        expect(result.snapshot.conversations.map((c) => c.id), ['z']);
        expect(result.snapshot.sinceToken, 'fresh');
      },
    );

    test('keeps following next_page_token over empty pages', () async {
      convAnswers
        ..add(list([], next: 'n1'))
        ..add(list([], next: 'n2'))
        ..add(list([conv('r', folder: Folder.FOLDER_REQUESTS)]));

      final result = await repo.refreshConversations(Folder.FOLDER_REQUESTS);

      expect(convRequests.map((r) => r.pageToken), ['', 'n1', 'n2']);
      expect(result.snapshot.conversations.map((c) => c.id), ['r']);
    });
  });

  group('mutations', () {
    test(
      'send caches the message and the conversation; key is passed',
      () async {
        sendAnswer = pb.SendMessageResponse(
          message: msg(1, conversationId: 'c9', fromSelf: true),
          conversation: conv('c9'),
        );

        await repo.sendMessage(
          idempotencyKey: 'key-1',
          text: 'hi',
          recipientUserId: 'u-9',
        );

        expect(
          (await repo.cachedThread('c9')).messages.single.fromSelf,
          isTrue,
        );
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX))
              .conversations
              .single
              .id,
          'c9',
        );
      },
    );

    test('send and accept send no RPC while the caller flag is off', () async {
      flagOn = false;
      await expectLater(
        repo.sendMessage(idempotencyKey: 'k', text: 't', conversationId: 'c1'),
        throwsA(isA<FeatureDisabledException>()),
      );
      await expectLater(
        repo.acceptMessageRequest(idempotencyKey: 'k', conversationId: 'c1'),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(transport.calledProcedures, isEmpty);
    });

    test(
      'reads and clean-up still work for a caller with the flag off',
      () async {
        flagOn = false;
        msgAnswers.add(thread(msgs(1, 1)));
        await repo.refreshThread('c1');
        await repo.markConversationRead(
          idempotencyKey: 'k',
          conversationId: 'c1',
        );
        await repo.deleteConversation(
          idempotencyKey: 'k2',
          conversationId: 'c1',
        );
        expect(transport.calledProcedures, [_listMsgs, _read, _delete]);
        expect((await repo.cachedThread('c1')).messages, isEmpty);
      },
    );

    test('accept moves the cached conversation to the inbox', () async {
      convAnswers.add(
        pb.ListConversationsResponse(
          conversations: [
            conv(
              'q',
              folder: Folder.FOLDER_REQUESTS,
              state: ConversationState.CONVERSATION_STATE_REQUEST,
            ),
          ],
          sinceToken: 's',
        ),
      );
      await repo.refreshConversations(Folder.FOLDER_REQUESTS);

      await repo.acceptMessageRequest(idempotencyKey: 'k', conversationId: 'q');

      expect(
        (await repo.cachedConversations(Folder.FOLDER_REQUESTS)).conversations,
        isEmpty,
      );
      final inbox = await repo.cachedConversations(Folder.FOLDER_INBOX);
      expect(
        inbox.conversations.single.state,
        ConversationState.CONVERSATION_STATE_ACCEPTED,
      );
    });

    group('persisted request count', () {
      pb.ListConversationsResponse list(
        List<pb.Conversation> items, {
        String since = 's1',
        int requests = 0,
      }) => pb.ListConversationsResponse(
        conversations: items,
        sinceToken: since,
        requestCount: Int64(requests),
      );

      pb.Conversation request(String id) => conv(
        id,
        folder: Folder.FOLDER_REQUESTS,
        state: ConversationState.CONVERSATION_STATE_REQUEST,
      );

      Future<void> seed({required int requests}) async {
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [request('q1'), request('q2')],
            sinceToken: 'r',
          ),
        );
        await repo.refreshConversations(Folder.FOLDER_REQUESTS);
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [conv('a')],
            sinceToken: 'i',
            requestCount: Int64(requests),
          ),
        );
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        convRequests.clear();
      }

      test('a warm start reads the count from disk with no network', () async {
        convAnswers.add(list([conv('a')], requests: 3));
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        convRequests.clear();

        final restarted = MessagingRepository(
          apiClient: ApiClient.withTransport(transport),
          store: MessagingStore(db),
          gate: gate,
          rateLimitHold: hold,
        );
        final cached = await restarted.cachedConversations(Folder.FOLDER_INBOX);

        expect(cached.requestCount, 3);
        expect(convRequests, isEmpty);
        expect(
          (await restarted.cachedConversations(Folder.FOLDER_REQUESTS))
              .requestCount,
          isNull,
        );
      });

      test('is unknown (null) before any first INBOX page', () async {
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          isNull,
        );
      });

      test(
        'a first INBOX page and a since refresh both overwrite it',
        () async {
          convAnswers.add(list([conv('a')], requests: 3));
          await repo.refreshConversations(Folder.FOLDER_INBOX);
          convAnswers.add(list([conv('a')], since: 's2', requests: 4));
          final since = await repo.refreshConversations(Folder.FOLDER_INBOX);
          expect(since.requestCount, 4);
          expect(since.snapshot.requestCount, 4);

          // A cold reopen (rejected since token) carries a fresh count.
          await store.clearConversationsSince(
            Folder.FOLDER_INBOX,
            session: store.session,
          );
          convAnswers.add(list([conv('a')], requests: 0));
          await repo.refreshConversations(Folder.FOLDER_INBOX);

          expect(
            (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
            0,
          );
        },
      );

      test('an INBOX since refresh applies request_count with no cold open '
          '(W7-37)', () async {
        await seed(requests: 0);
        convAnswers.add(list([conv('a')], since: 's2', requests: 1));

        final result = await repo.refreshConversations(Folder.FOLDER_INBOX);

        expect(convRequests.single.sinceToken, 'i');
        expect(result.requestCount, 1);
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          1,
        );
      });

      test('after Accept the next since refresh answering 0 lands on 0 '
          '(W7-37)', () async {
        await seed(requests: 0);
        convAnswers.add(list([conv('a')], since: 's2', requests: 1));
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        await repo.acceptMessageRequest(
          idempotencyKey: 'k',
          conversationId: 'q1',
        );
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          0,
        );
        convAnswers.add(list([conv('a')], since: 's3', requests: 0));

        final result = await repo.refreshConversations(Folder.FOLDER_INBOX);

        expect(result.requestCount, 0);
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          0,
        );
      });

      test('a REQUESTS since refresh and an older INBOX page leave the '
          'stored count alone (W7-37)', () async {
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [conv('a')],
            sinceToken: 'i',
            nextPageToken: 'older',
            requestCount: Int64(2),
          ),
        );
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [request('q1')],
            sinceToken: 'r',
          ),
        );
        await repo.refreshConversations(Folder.FOLDER_REQUESTS);
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [request('q1')],
            sinceToken: 'r2',
          ),
        );
        final requestsSince = await repo.refreshConversations(
          Folder.FOLDER_REQUESTS,
        );
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [conv('z', minutesAgo: 90)],
            sinceToken: 'i2',
          ),
        );
        await repo.loadOlderConversations(Folder.FOLDER_INBOX);

        expect(requestsSince.requestCount, isNull);
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          2,
        );
      });

      test('a since refresh sent before an Accept does not undo its -1 '
          '(W7-37 race)', () async {
        await seed(requests: 2);
        final gateOpen = Completer<void>();
        convGate = gateOpen;
        // Answers with the count from before the Accept.
        convAnswers.add(list([conv('a'), conv('n')], since: 's2', requests: 2));

        final refresh = repo.refreshConversations(Folder.FOLDER_INBOX);
        await pumpEventQueue();
        await repo.acceptMessageRequest(
          idempotencyKey: 'k',
          conversationId: 'q1',
        );
        gateOpen.complete();
        final result = await refresh;

        // Rows and token are applied, the stale count is not.
        expect(result.snapshot.conversations.map((c) => c.id), contains('n'));
        expect(result.snapshot.sinceToken, 's2');
        expect(result.requestCount, 1);
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          1,
        );
      });

      test('accepting a request lowers it by one', () async {
        await seed(requests: 2);

        await repo.acceptMessageRequest(
          idempotencyKey: 'k',
          conversationId: 'q1',
        );

        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          1,
        );
      });

      test('deleting a request lowers it, never below 0', () async {
        await seed(requests: 1);

        await repo.deleteConversation(
          idempotencyKey: 'k1',
          conversationId: 'q1',
        );
        await repo.deleteConversation(
          idempotencyKey: 'k2',
          conversationId: 'q2',
        );

        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          0,
        );
      });

      test('deleting an inbox conversation leaves it alone', () async {
        await seed(requests: 2);

        await repo.deleteConversation(idempotencyKey: 'k', conversationId: 'a');

        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          2,
        );
      });

      test('accept answered NOT_FOUND still throws, but the cache is cleaned, '
          'the count lowered and the lists told', () async {
        await seed(requests: 2);
        var changes = 0;
        final sub = repo.conversationsChanged.listen((_) => changes++);
        addTearDown(sub.cancel);
        readAnswer = const NotFoundException('raw-not-found');
        transport.calledProcedures.clear();

        await expectLater(
          repo.acceptMessageRequest(idempotencyKey: 'k', conversationId: 'q1'),
          throwsA(isA<NotFoundException>()),
        );
        await pumpEventQueue();

        expect(transport.calledProcedures, [_accept]);
        final requests = await repo.cachedConversations(Folder.FOLDER_REQUESTS);
        expect(requests.conversations.map((c) => c.id), ['q2']);
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          1,
        );
        expect(changes, 1);
      });

      test('delete answered NOT_FOUND counts as done: the cache is cleaned, '
          'the count lowered and the lists told', () async {
        await seed(requests: 2);
        var changes = 0;
        final sub = repo.conversationsChanged.listen((_) => changes++);
        addTearDown(sub.cancel);
        readAnswer = const NotFoundException('raw-not-found');
        transport.calledProcedures.clear();

        await repo.deleteConversation(
          idempotencyKey: 'k',
          conversationId: 'q1',
        );
        await pumpEventQueue();

        expect(transport.calledProcedures, [_delete]);
        final requests = await repo.cachedConversations(Folder.FOLDER_REQUESTS);
        expect(requests.conversations.map((c) => c.id), ['q2']);
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          1,
        );
        expect(changes, 1);
      });

      test('a delete that fails otherwise leaves the cache and the lists '
          'alone', () async {
        await seed(requests: 2);
        var changes = 0;
        final sub = repo.conversationsChanged.listen((_) => changes++);
        addTearDown(sub.cancel);
        readAnswer = const NetworkException('raw-socket');

        await expectLater(
          repo.deleteConversation(idempotencyKey: 'k', conversationId: 'q1'),
          throwsA(isA<NetworkException>()),
        );
        await pumpEventQueue();

        expect(
          (await repo.cachedConversations(Folder.FOLDER_REQUESTS)).conversations
              .map((c) => c.id),
          unorderedEquals(['q1', 'q2']),
        );
        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          2,
        );
        expect(changes, 0);
      });

      group('dropBlockedRequest (W7-18)', () {
        test('removes only the list row: no call, the count and the thread '
            'stay, the lists are told', () async {
          await seed(requests: 2);
          msgAnswers.add(
            thread([
              msg(2, conversationId: 'q1'),
              msg(1, conversationId: 'q1'),
            ], withConversation: false),
          );
          await repo.refreshThread('q1');
          transport.calledProcedures.clear();
          var changes = 0;
          final sub = repo.conversationsChanged.listen((_) => changes++);
          addTearDown(sub.cancel);

          await repo.dropBlockedRequest('q1');
          await pumpEventQueue();

          expect(transport.calledProcedures, isEmpty);
          expect(
            (await repo.cachedConversations(Folder.FOLDER_REQUESTS))
                .conversations
                .map((c) => c.id),
            ['q2'],
          );
          expect(
            (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
            2,
            reason: 'the next first Inbox page corrects the count',
          );
          expect((await repo.cachedThread('q1')).messages, hasLength(2));
          expect(changes, 1);
        });

        test(
          'an inbox conversation and an unknown id are left alone',
          () async {
            await seed(requests: 2);
            var changes = 0;
            final sub = repo.conversationsChanged.listen((_) => changes++);
            addTearDown(sub.cancel);

            await repo.dropBlockedRequest('a');
            await repo.dropBlockedRequest('nope');
            await pumpEventQueue();

            expect(
              (await repo.cachedConversations(Folder.FOLDER_INBOX))
                  .conversations
                  .map((c) => c.id),
              ['a'],
            );
            expect(changes, 0);
          },
        );
      });

      test('a failed accept leaves it alone', () async {
        await seed(requests: 2);
        readAnswer = const UnknownApiException('boom');

        await expectLater(
          repo.acceptMessageRequest(idempotencyKey: 'k', conversationId: 'q1'),
          throwsA(isA<AppException>()),
        );

        expect(
          (await repo.cachedConversations(Folder.FOLDER_INBOX)).requestCount,
          2,
        );
      });
    });

    test(
      'accept and delete announce a cache change; a failure does not',
      () async {
        convAnswers.add(
          pb.ListConversationsResponse(
            conversations: [
              conv(
                'q',
                folder: Folder.FOLDER_REQUESTS,
                state: ConversationState.CONVERSATION_STATE_REQUEST,
              ),
              conv(
                'r',
                folder: Folder.FOLDER_REQUESTS,
                state: ConversationState.CONVERSATION_STATE_REQUEST,
              ),
            ],
            sinceToken: 's',
          ),
        );
        await repo.refreshConversations(Folder.FOLDER_REQUESTS);
        var changes = 0;
        final sub = repo.conversationsChanged.listen((_) => changes++);
        addTearDown(sub.cancel);

        await repo.acceptMessageRequest(
          idempotencyKey: 'k',
          conversationId: 'q',
        );
        await pumpEventQueue();
        expect(changes, 1);

        await repo.deleteConversation(
          idempotencyKey: 'k2',
          conversationId: 'r',
        );
        await pumpEventQueue();
        expect(changes, 2);

        readAnswer = const UnknownApiException('boom');
        await expectLater(
          repo.acceptMessageRequest(idempotencyKey: 'k3', conversationId: 'z'),
          throwsA(isA<AppException>()),
        );
        await pumpEventQueue();
        expect(changes, 2);
      },
    );

    test('mark read zeroes the cached unread count', () async {
      convAnswers.add(
        pb.ListConversationsResponse(conversations: [conv('a', unread: 4)]),
      );
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      await repo.markConversationRead(idempotencyKey: 'k', conversationId: 'a');
      final inbox = await repo.cachedConversations(Folder.FOLDER_INBOX);
      expect(inbox.conversations.single.unreadCount.toInt(), 0);
    });

    test('a send that finishes after sign-out writes nothing', () async {
      sendAnswer = pb.SendMessageResponse(
        message: msg(1, conversationId: 'c9'),
        conversation: conv('c9'),
      );
      final pending = repo.sendMessage(
        idempotencyKey: 'k',
        text: 't',
        conversationId: 'c9',
      );
      db.sessionEpoch.end();
      await pending;
      await db.clearAll();
      expect((await repo.cachedThread('c9')).messages, isEmpty);
    });
  });

  group('sign-out', () {
    test('clearAll leaves no message, conversation or token row', () async {
      convAnswers.add(
        pb.ListConversationsResponse(
          conversations: [conv('c1')],
          sinceToken: 's',
        ),
      );
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      msgAnswers.add(thread(msgs(1, 3), next: 'n'));
      await repo.refreshThread('c1');

      db.sessionEpoch.end();
      await db.clearAll();

      expect(await db.select(db.conversationEntries).get(), isEmpty);
      expect(await db.select(db.messageEntries).get(), isEmpty);
      expect(await db.select(db.messagingStateEntries).get(), isEmpty);
    });

    test('a response in flight at sign-out is dropped, not written', () async {
      msgAnswers.add(thread(msgs(1, 3)));
      final pending = repo.refreshThread('c1');
      db.sessionEpoch.end();
      await pending;
      await db.clearAll();
      expect(await db.select(db.messageEntries).get(), isEmpty);
      expect(await db.select(db.messagingStateEntries).get(), isEmpty);
    });
  });

  group('RATE_LIMITED', () {
    final limited = withDetail(
      connect.Code.resourceExhausted,
      common.ErrorReason.ERROR_REASON_RATE_LIMITED,
      metadata: {'limit': 'search_daily'},
    );

    test('a composer alive across clearSession cannot write the old '
        "user's text back", () async {
      final cubit = MessageComposerCubit(
        repository: repo,
        encryptionRequired: () => false,
        outbox: repo.outbox,
        conversationId: 'c1',
      )..textChanged('first');
      expect(repo.outbox.draftOf('c1'), 'first');

      repo.clearSession();
      cubit.textChanged('old user, still typing');
      await cubit.close();

      expect(repo.outbox.isEmpty, isTrue);
      final next = MessageComposerCubit(
        repository: repo,
        encryptionRequired: () => false,
        outbox: repo.outbox,
        conversationId: 'c1',
      );
      expect(next.state.draft.text, isEmpty);
      await next.close();
    });

    test('clearSession empties the message outbox', () {
      repo.outbox.save('c1', draft: 'private', rows: const []);
      expect(repo.outbox.draftOf('c1'), 'private');
      repo.clearSession();
      expect(repo.outbox.draftOf('c1'), isEmpty);
      expect(repo.outbox.isEmpty, isTrue);
    });

    test('forgetIdKinds (public_ids flipped) drops the unsent messages of '
        'threads that do not exist yet and keeps the others', () {
      final draftScope = MessageOutbox.draftScope('old-kind-user-id');
      repo.outbox
        ..save(draftScope, draft: 'hello there', rows: const [])
        ..save('c1', draft: 'my reply', rows: const []);

      expect(repo.forgetIdKinds(), 1);

      expect(repo.outbox.draftOf(draftScope), isEmpty);
      expect(repo.outbox.draftOf('c1'), 'my reply');
    });

    test('clearSession releases the read hold', () {
      hold.record(const RateLimitedException('slow down'));
      repo.clearSession();
      expect(hold.check(), isNull);
    });

    test(
      'is held in the shared RateLimitHold; reads send no RPC until it clears',
      () async {
        msgAnswers.add(limited);
        await expectLater(
          repo.pollThread('c1'),
          throwsA(isA<RateLimitedException>()),
        );
        expect(hold.check(), isNotNull);

        await expectLater(
          repo.pollThread('c1'),
          throwsA(isA<RateLimitedException>()),
        );
        await expectLater(
          repo.refreshConversations(Folder.FOLDER_INBOX),
          throwsA(isA<RateLimitedException>()),
        );
        expect(transport.calledProcedures, [_listMsgs]);

        clock += const Duration(minutes: 6);
        msgAnswers.add(thread(msgs(1, 1)));
        await repo.pollThread('c1');
        expect(transport.calledProcedures, [_listMsgs, _listMsgs]);
      },
    );

    test('holds the ThreadPoller until the hold clears', () async {
      final poller = TimerThreadPoller(
        pull: () => repo.pollThread('c1'),
        rateLimitHold: hold,
        monotonic: () => clock,
      )..start();
      addTearDown(poller.dispose);

      msgAnswers.add(limited);
      poller.onPush();
      await pumpEventQueue();
      expect(transport.calledProcedures, [_listMsgs]);

      // A push while held does not pull.
      poller.onPush();
      await pumpEventQueue();
      expect(transport.calledProcedures, [_listMsgs]);

      clock += const Duration(minutes: 6);
      msgAnswers.add(thread(msgs(1, 1)));
      poller.onPush();
      await pumpEventQueue();
      expect(transport.calledProcedures, [_listMsgs, _listMsgs]);
    });

    test('a send RATE_LIMITED answer does not hold reads', () async {
      sendAnswer = limited;
      await expectLater(
        repo.sendMessage(idempotencyKey: 'k', text: 't', conversationId: 'c1'),
        throwsA(isA<RateLimitedException>()),
      );
      expect(hold.check(), isNull);
    });
  });

  group('errors', () {
    test(
      'CANNOT_MESSAGE, LIMIT_REACHED and DEGRADED_MODE reach the caller typed',
      () async {
        sendAnswer = withDetail(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_CANNOT_MESSAGE,
        );
        await expectLater(
          repo.sendMessage(
            idempotencyKey: 'k',
            text: 't',
            recipientUserId: 'u',
          ),
          throwsA(isA<CannotMessageException>()),
        );
        sendAnswer = withDetail(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
          metadata: {'limit': 'dm_new_daily'},
        );
        await expectLater(
          repo.sendMessage(
            idempotencyKey: 'k',
            text: 't',
            recipientUserId: 'u',
          ),
          throwsA(
            isA<LimitReachedException>().having(
              (e) => e.quota,
              'quota',
              'dm_new_daily',
            ),
          ),
        );
        sendAnswer = withDetail(
          connect.Code.unavailable,
          common.ErrorReason.ERROR_REASON_DEGRADED_MODE,
        );
        await expectLater(
          repo.sendMessage(
            idempotencyKey: 'k',
            text: 't',
            recipientUserId: 'u',
          ),
          throwsA(isA<DegradedModeException>()),
        );
      },
    );

    test(
      'FEATURE_DISABLED on a read asks GetMe once and stops all calls',
      () async {
        msgAnswers.add(
          withDetail(
            connect.Code.failedPrecondition,
            common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
            metadata: {'feature': 'messaging'},
          ),
        );
        await expectLater(
          repo.refreshThread('c1'),
          throwsA(isA<FeatureDisabledException>()),
        );
        expect(disabledAsked, 1);
        await expectLater(
          repo.refreshThread('c1'),
          throwsA(isA<FeatureDisabledException>()),
        );
        expect(transport.calledProcedures, [_listMsgs]);
      },
    );
  });

  group('a request the caller sent (W7-25b)', () {
    pb.Conversation sentRow() => conv(
      'c1',
      state: ConversationState.CONVERSATION_STATE_REQUEST,
    ).deepCopy()..canReply = true;

    pb.ListConversationsResponse inbox(List<pb.Conversation> items) =>
        pb.ListConversationsResponse(conversations: items, sinceToken: 's');

    test(
      'the list row keeps REQUEST in INBOX through a cold open and a refresh',
      () async {
        convAnswers.add(inbox([sentRow()]));
        await repo.refreshConversations(Folder.FOLDER_INBOX);

        var row = (await repo.cachedConversation('c1'))!;
        expect(row.state, ConversationState.CONVERSATION_STATE_REQUEST);
        expect(row.folder, Folder.FOLDER_INBOX);

        convAnswers.add(inbox([sentRow()]));
        await repo.refreshConversations(Folder.FOLDER_INBOX);
        row = (await repo.cachedConversation('c1'))!;
        expect(row.state, ConversationState.CONVERSATION_STATE_REQUEST);
        expect(row.folder, Folder.FOLDER_INBOX);
      },
    );

    test('an Inbox refresh that brings the accept tells the lists, once, '
        'and a refresh that changes no state stays quiet', () async {
      convAnswers.add(inbox([sentRow()]));
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      var changes = 0;
      final sub = repo.conversationsChanged.listen((_) => changes++);
      addTearDown(sub.cancel);

      convAnswers.add(inbox([sentRow()]));
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      await pumpEventQueue();
      expect(changes, 0);

      convAnswers.add(inbox([conv('c1')]));
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      await pumpEventQueue();

      expect(changes, 1);
      final row = (await repo.cachedConversation('c1'))!;
      expect(row.state, ConversationState.CONVERSATION_STATE_ACCEPTED);
    });

    test('a REQUESTS refresh never fires it', () async {
      var changes = 0;
      final sub = repo.conversationsChanged.listen((_) => changes++);
      addTearDown(sub.cancel);
      convAnswers.add(inbox([conv('q', folder: Folder.FOLDER_REQUESTS)]));
      await repo.refreshConversations(Folder.FOLDER_REQUESTS);
      await pumpEventQueue();

      expect(changes, 0);
    });

    test('noteSentRequestAnswered makes the row ACCEPTED locally with no '
        'request, and leaves a received request alone', () async {
      convAnswers.add(
        inbox([
          sentRow(),
          conv(
            'q',
            folder: Folder.FOLDER_REQUESTS,
            state: ConversationState.CONVERSATION_STATE_REQUEST,
          ),
        ]),
      );
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      transport.calledProcedures.clear();
      var changes = 0;
      final sub = repo.conversationsChanged.listen((_) => changes++);
      addTearDown(sub.cancel);

      await repo.noteSentRequestAnswered('c1');
      await repo.noteSentRequestAnswered('q');
      await pumpEventQueue();

      final sent = (await repo.cachedConversation('c1'))!;
      expect(sent.state, ConversationState.CONVERSATION_STATE_ACCEPTED);
      expect(sent.folder, Folder.FOLDER_INBOX);
      final received = (await repo.cachedConversation('q'))!;
      expect(received.state, ConversationState.CONVERSATION_STATE_REQUEST);
      expect(received.folder, Folder.FOLDER_REQUESTS);
      expect(changes, 1);
      expect(transport.calledProcedures, isEmpty);
    });
  });

  group('server rows reported to the pipeline (onServerConversationRow)', () {
    late List<pb.Conversation> seen;

    setUp(() {
      seen = [];
      repo.onServerConversationRow = (row, _) => seen.add(row);
    });

    pb.ListConversationsResponse page(
      List<pb.Conversation> items, {
      String since = 's1',
    }) => pb.ListConversationsResponse(conversations: items, sinceToken: since);

    test('every row of an inbox and of a requests answer, as the server '
        'sent it', () async {
      convAnswers
        ..add(page([conv('a'), conv('b')]))
        ..add(
          page([
            conv(
              'q',
              folder: Folder.FOLDER_REQUESTS,
              state: ConversationState.CONVERSATION_STATE_REQUEST,
            ),
          ]),
        );

      await repo.refreshConversations(Folder.FOLDER_INBOX);
      await repo.refreshConversations(Folder.FOLDER_REQUESTS);

      expect(seen.map((r) => r.id), ['a', 'b', 'q']);
      expect(seen.last.folder, Folder.FOLDER_REQUESTS);
      expect(seen.last.state, ConversationState.CONVERSATION_STATE_REQUEST);
    });

    test('a since refresh reports its rows too', () async {
      convAnswers
        ..add(page([conv('a')]))
        ..add(page([conv('b')], since: 's2'));
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      await repo.refreshConversations(Folder.FOLDER_INBOX);

      expect(seen.map((r) => r.id), ['a', 'b']);
    });

    test('the header of a first-page ListMessages answer', () async {
      msgAnswers.add(thread(msgs(1, 2)));

      await repo.refreshThread('c1');

      expect(seen.map((r) => r.id), ['c1']);
      expect(msgRequests.single.sinceToken, isEmpty);
      expect(msgRequests.single.pageToken, isEmpty);
    });

    test('no header of a since page, an older page or a search page, even '
        'a header the answer carries', () async {
      msgAnswers.add(thread(msgs(1, 2), next: 'older'));
      await repo.refreshThread('c1');
      seen.clear();
      // A since page: the server sends no header; even a forged one is not a
      // first-page sight.
      msgAnswers.add(thread([msg(3)], since: 's2'));
      await repo.refreshThread('c1');
      msgAnswers.add(thread([msg(5)], since: 's3'));
      await repo.loadOlderMessages('c1');
      msgAnswers.add(thread(msgs(6, 7)));
      await repo.fetchOlderForSearch('c1', 'tok');
      expect(msgRequests.map((r) => r.pageToken), ['', '', 'older', 'tok']);
      expect(seen, isEmpty);
    });

    test('a search page leaves out what was deleted for me and what has '
        'disappeared, as the thread does', () async {
      await repo.hideMessageForMe(conversationId: 'c1', messageId: hexId(6));
      final now = DateTime.now().toUtc();
      msgAnswers.add(
        thread([
          msg(8, text: 'gone')
            ..expiresAt = ts.Timestamp.fromDateTime(
              now.subtract(const Duration(minutes: 1)),
            ),
          msg(7, text: 'kept'),
          msg(6, text: 'deleted for me'),
        ]),
      );
      final found = await repo.fetchOlderForSearch('c1', 'tok');
      expect(found.messages.map((m) => m.id), [hexId(7)]);
    });

    test('rows say whether they came from a list or from a first-page '
        'header', () async {
      final kinds = <String, bool>{};
      repo.onServerConversationRow = (row, fromList) =>
          kinds[row.id] = fromList;
      convAnswers.add(page([conv('a')]));
      msgAnswers.add(thread(msgs(1, 2)));

      await repo.refreshConversations(Folder.FOLDER_INBOX);
      await repo.refreshThread('c1');

      expect(kinds, {'a': true, 'c1': false});
    });

    test('a first-page header for another conversation than the one asked '
        'is not reported', () async {
      final foreign = pb.ListMessagesResponse(
        messages: msgs(1, 2),
        sinceToken: 's1',
        conversation: conv('other'),
      );
      msgAnswers.add(foreign);

      await repo.refreshThread('c1');

      expect(seen, isEmpty);
    });

    test('a row read from the cache is never reported', () async {
      convAnswers.add(page([conv('a')]));
      await repo.refreshConversations(Folder.FOLDER_INBOX);
      seen.clear();

      await repo.cachedConversations(Folder.FOLDER_INBOX);
      await repo.cachedConversation('a');
      await repo.cachedConversationWith('u-a');
      await repo.cachedThread('a');

      expect(seen, isEmpty);
    });

    test('a send answer is never reported', () async {
      sendAnswer = pb.SendMessageResponse(
        message: msg(1, conversationId: 'c9', fromSelf: true),
        conversation: conv(
          'c9',
          folder: Folder.FOLDER_REQUESTS,
          state: ConversationState.CONVERSATION_STATE_REQUEST,
        ),
      );

      await repo.sendMessage(
        idempotencyKey: 'key-1',
        text: 'hi',
        recipientUserId: 'u-9',
      );
      await repo.noteSentRequestAnswered('c9');

      expect(seen, isEmpty);
    });

    test('an answer that lands after the cache session ended is not '
        'reported', () async {
      convAnswers.add(page([conv('a')]));
      convGate = Completer<void>();
      final pending = repo.refreshConversations(Folder.FOLDER_INBOX);
      await pumpEventQueue();
      db.sessionEpoch.end();
      convGate!.complete();
      await pending;

      expect(seen, isEmpty);
    });

    test('a throwing listener never fails the read', () async {
      repo.onServerConversationRow = (_, _) => throw StateError('listener');
      convAnswers.add(page([conv('a')]));

      final result = await repo.refreshConversations(Folder.FOLDER_INBOX);

      expect(result.snapshot.conversations.map((c) => c.id), ['a']);
    });
  });

  group('wantsFirstPage (a restarted thread gets its header)', () {
    late List<pb.Conversation> seen;

    setUp(() {
      seen = [];
      repo.onServerConversationRow = (row, _) => seen.add(row);
    });

    Future<void> cachedWithSince() async {
      msgAnswers.add(thread(msgs(1, 3)));
      await repo.refreshThread('c1');
      seen.clear();
      msgRequests.clear();
    }

    test('true: the refresh is a first-page read whose header is reported, '
        'one RPC, the first page replaces the cache, a fresh since '
        'token', () async {
      await cachedWithSince();
      final asked = <String>[];
      repo.wantsFirstPage = (id) {
        asked.add(id);
        return true;
      };
      msgAnswers.add(thread(msgs(3, 4), since: 's2'));

      final snap = await repo.refreshThread('c1');

      expect(asked, ['c1']);
      expect(msgRequests, hasLength(1));
      expect(msgRequests.single.sinceToken, isEmpty);
      expect(seen.map((r) => r.id), ['c1']);
      expect(snap.sinceToken, 's2');
      expect(snap.messages.map((m) => m.id), contains(hexId(4)));
      expect(snap.messages.map((m) => m.id), contains(hexId(3)));
    });

    test('false: the since poll stays, and no header is reported', () async {
      await cachedWithSince();
      repo.wantsFirstPage = (_) => false;
      msgAnswers.add(thread([msg(4)], since: 's2'));

      await repo.refreshThread('c1');

      expect(msgRequests.single.sinceToken, 's1');
      expect(seen, isEmpty);
    });

    test('a throwing predicate reads as false; none is asked for a cold '
        'open', () async {
      var asked = 0;
      repo.wantsFirstPage = (_) {
        asked++;
        throw StateError('predicate');
      };
      msgAnswers.add(thread(msgs(1, 3)));
      await repo.refreshThread('c1');
      expect(asked, 0, reason: 'no since token: already a first page');

      msgAnswers.add(thread([msg(4)], since: 's2'));
      await repo.refreshThread('c1');

      expect(asked, 1);
      expect(msgRequests.last.sinceToken, 's1');
    });
  });

  group('onConversationBlocked', () {
    test('fires after the user blocked the peer from the thread, for any '
        'conversation', () async {
      final blocked = <String>[];
      repo.onConversationBlocked = blocked.add;

      await repo.dropBlockedRequest('c1');

      expect(blocked, ['c1']);
    });
  });
}
