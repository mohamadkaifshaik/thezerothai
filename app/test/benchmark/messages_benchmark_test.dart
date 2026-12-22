// How long the encrypted messages take to show, and how much they decrypt
// (messages plan P0.5; results in docs/audits/). It drives the real screens,
// cubits, pipeline and vault files; the server, the MLS engine and the vault
// cipher are fakes, and every server call takes [_latency].
//
//   MESSAGES_BENCH=label scripts/bench-messages.sh
//
// The counts are exact and the same on every machine. The times are of a debug
// build on the computer that runs it: compare them only with each other.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging_impl.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/groups/data/groups_repository.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/core/crypto/mls_derivations.dart' show reportCommitment;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../features/messages/groups/group_world.dart';
import '../support/fakes/fake_encryption_device.dart';
import '../support/rigs/e2ee_pipeline_harness.dart';
import '../support/rigs/e2ee_pipeline_rig.dart';
import '../support/rigs/messaging_flow_rig.dart';

const _label = String.fromEnvironment('MESSAGES_BENCH');
const _out = String.fromEnvironment('MESSAGES_BENCH_OUT');
const _latency = Duration(milliseconds: 80);

/// Openings of each thread and inbox; the median counts.
const _runs = 5;

/// A third of the frames of one scroll.
const _frames = 240;

/// A reaction for every so many messages.
const _reactionEvery = 5;

const _sizes = [50, 500, 5000];

String _id(int n) => n.toRadixString(16).padLeft(32, '0');

final Uint8List _device = Uint8List.fromList(utf8.encode('peer-device-0001'));

/// About as long as a chat message is.
String _text(int i) =>
    'Message $i: ${'see you at the usual place, a little later. ' * (1 + i % 3)}';

Uint8List _content(String text, {pb.MessageReaction? reaction}) =>
    encodeMessageContent(
      text: text,
      reportKey: Uint8List(32),
      reaction: reaction,
    );

/// [n] messages of [conversation], one a minute up to [now], every second one
/// mine, and a reaction for each [_reactionEvery]th.
Future<void> _seed(
  SecureVault vault,
  String conversation,
  int n,
  DateTime now, {
  int epoch = 1,
}) async {
  for (var from = 0; from < n; from += 500) {
    await vault.transaction((tx) async {
      for (var i = from; i < from + 500 && i < n; i++) {
        final at = now
            .subtract(Duration(minutes: n - i))
            .microsecondsSinceEpoch;
        StoredMessage row(String id, Uint8List content, int kind) =>
            StoredMessage(
              conversationId: conversation,
              messageId: id,
              createdAtMicros: at,
              mine: i.isOdd,
              state: StoredMessageState.visible,
              generation: 1,
              epoch: epoch,
              content: content,
              senderDeviceId: _device,
              controlKind: kind,
            );
        await tx.putMessage(row(_id(0x1000000 + i), _content(_text(i)), 0));
        if (i % _reactionEvery == 0) {
          await tx.putMessage(
            row(
              _id(0x2000000 + i),
              _content(
                '',
                reaction: pb.MessageReaction(
                  targetMessageId: _id(0x1000000 + i),
                  emoji: '👍',
                ),
              ),
              StoredMessageControlKind.reaction,
            ),
          );
        }
      }
    });
  }
}

final List<Map<String, Object>> _results = [];

void _record(String what, int size, Map<String, Object> values) {
  final row = {'what': what, 'size': size, ...values};
  _results.add(row);
  debugPrint('BENCH ${jsonEncode(row)}');
}

int _median(List<int> values) => ([...values]..sort())[values.length ~/ 2];

double _ms(int micros) => (micros / 100).round() / 10;

Map<String, Object> _frameStats(List<int> micros) {
  final sorted = [...micros]..sort();
  int at(double p) => sorted[((sorted.length - 1) * p).round()];
  return {
    'frame_avg_ms': _ms(micros.reduce((a, b) => a + b) ~/ micros.length),
    'frame_p90_ms': _ms(at(0.9)),
    'frame_p99_ms': _ms(at(0.99)),
    'frame_worst_ms': _ms(sorted.last),
  };
}

/// Pumps frames until [done]; the time since [clock] started.
Future<int> _until(
  WidgetTester tester,
  Stopwatch clock,
  bool Function() done,
  String what,
) async {
  while (clock.elapsed < const Duration(seconds: 60)) {
    await tester.pump();
    if (done()) return clock.elapsedMicroseconds;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  fail('never: $what');
}

/// Lets everything that was started finish.
Future<void> _quiet(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 20; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump();
  }
}

/// Scrolls the thread toward its oldest row and back, three times [_frames]
/// frames of 90 px, and answers what each frame took to build, lay out and paint.
Future<List<int>> _scroll(WidgetTester tester) async {
  final position = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .firstWhere((s) => s.widget.axisDirection == AxisDirection.up)
      .position;
  final frames = <int>[];
  var step = 90.0;
  for (var i = 0; i < 3 * _frames; i++) {
    var next = position.pixels + step;
    if (next > position.maxScrollExtent || next < 0) {
      step = -step;
      next = position.pixels + step;
    }
    position.jumpTo(next.clamp(0, position.maxScrollExtent));
    final clock = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 16));
    frames.add(clock.elapsedMicroseconds);
  }
  position.jumpTo(0);
  await tester.pump();
  return frames;
}

class _SlowServer extends FakeMessagingServer {
  _SlowServer({super.conversations});

  @override
  Future<Object> handle(String procedure, Object input) async {
    await Future<void>.delayed(_latency);
    return super.handle(procedure, input);
  }
}

pb.Conversation _conversation(int i, String id, DateTime at) => pb.Conversation(
  id: id,
  kind: ConversationKind.CONVERSATION_KIND_DIRECT,
  peer: common.AuthorSnapshot(
    userId: 'ref-bob',
    handle: 'person$i',
    displayName: 'Person $i',
  ),
  state: ConversationState.CONVERSATION_STATE_ACCEPTED,
  folder: Folder.FOLDER_INBOX,
  canReply: true,
  encryption: ConversationEncryption.CONVERSATION_ENCRYPTION_MLS,
  updatedAt: ts.Timestamp.fromDateTime(at),
  lastMessage: pb.MessagePreview(
    encrypted: true,
    state: MessageState.MESSAGE_STATE_VISIBLE,
    createdAt: ts.Timestamp.fromDateTime(at),
  ),
);

Finder get _bubbles => find.byType(MessageBubble);

void main() {
  group(
    'messages benchmark ($_label)',
    skip: _label.isEmpty
        ? 'MESSAGES_BENCH is empty: run scripts/bench-messages.sh'
        : null,
    _benchmarks,
  );
}

void _benchmarks() {
  tearDownAll(() {
    if (_out.isEmpty) return;
    File(_out).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'label': _label,
        'latency_ms': _latency.inMilliseconds,
        'runs': _runs,
        'frames': 3 * _frames,
        'dart': Platform.version.split(' ').first,
        'cpus': Platform.numberOfProcessors,
        'results': _results,
      }),
    );
  });

  // The first thread warms the code up and is not counted.
  for (final (n, count) in [(50, false), for (final n in _sizes) (n, true)]) {
    testWidgets(
      'one-to-one, $n messages${count ? '' : ' (warm-up)'}',
      (tester) => tester.runAsync(() => _oneToOne(tester, n, count: count)),
      timeout: const Timeout(Duration(minutes: 5)),
    );
    testWidgets(
      'group, $n messages${count ? '' : ' (warm-up)'}',
      (tester) => tester.runAsync(() => _group(tester, n, count: count)),
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
  testWidgets(
    'inbox of 50 chats',
    (tester) => tester.runAsync(() => _inbox(tester)),
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

Future<void> _oneToOne(
  WidgetTester tester,
  int n, {
  required bool count,
}) async {
  final c = _id(0xc1);
  final h = await PipelineHarness.create();
  final bob = await RigPeer.create('bob');
  h.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
  final offer = await h.offer(c, bob);
  await h.ready();
  final now = h.rig.clock.now();
  await _seed(h.rig.device.vault, c, n, now);
  final port = EncryptedMessagingImpl(h.pipeline);
  final cipher = h.rig.device.cipher;
  final ref = ThreadRef.conversation(c);

  final server = _SlowServer(conversations: [_conversation(1, c, now)]);
  final rig = MessagingFlowRig(
    server: server,
    flags: {'messaging', 'graph', 'reports', kFeatureE2eeDm},
  );
  // As after any earlier visit: the inbox row and the header are cached.
  await rig.messagingRepository.refreshConversations(Folder.FOLDER_INBOX);
  await rig.messagingRepository.refreshThread(c);

  final paints = <int>[];
  var openRows = 0;
  var answers = 0;
  for (var run = 0; run < _runs; run++) {
    await tester.pumpWidget(const SizedBox());
    await _quiet(tester, 200);
    final before = cipher.messagesOpened;
    server.calls.clear();
    final clock = Stopwatch()..start();
    await rig.pump(
      tester,
      location: AppRouter.messagePath(c),
      encrypted: port,
      device: FakeEncryptionDevice(),
      settle: false,
    );
    paints.add(
      await _until(
        tester,
        clock,
        () => _bubbles.evaluate().isNotEmpty,
        'first bubble',
      ),
    );
    answers = server.calls.length;
    await _quiet(tester);
    openRows = cipher.messagesOpened - before;
  }

  Future<int> incoming(int i) async {
    final before = cipher.messagesOpened;
    final content = _content('new message $i');
    final g = offer.add.group;
    final r = await g.owner.engine.encrypt(g.owner.state, g.state, content);
    g.state = r.groupState;
    h.rig.server.addMessage(
      pb.Message(
        id: _id(0x3000000 + i),
        conversationId: c,
        state: MessageState.MESSAGE_STATE_VISIBLE,
        createdAt: ts.Timestamp.fromDateTime(h.rig.clock.now()),
        ciphertext: r.ciphertext,
        mlsGeneration: Int64(1),
        mlsEpoch: Int64(r.epoch),
        reportCommitment: reportCommitment(content),
      ),
    );
    await h.pipeline.receiver.pullLive(c);
    await _until(
      tester,
      Stopwatch()..start(),
      () => find.text('new message $i').evaluate().isNotEmpty,
      'the new message',
    );
    await _quiet(tester, 200);
    return cipher.messagesOpened - before;
  }

  final perMessage = await incoming(1);
  final beforeScroll = cipher.messagesOpened;
  final loading = Stopwatch()..start();
  // The person scrolled up to the oldest message.
  var latest = await port.watchThread(ref).first;
  while (latest.hasMore) {
    await port.loadOlder(ref);
    latest = await port.watchThread(ref).first;
  }
  await _quiet(tester, 200);
  final loadedMs = loading.elapsedMicroseconds;
  final scrolledRows = cipher.messagesOpened - beforeScroll;
  final perMessageLoaded = await incoming(2);
  final frames = await _scroll(tester);

  if (count) {
    _record('one-to-one', n, {
      'first_paint_ms': _ms(_median(paints)),
      'answers_before_first_paint': answers,
      'rows_on_open': openRows,
      'rows_per_message': perMessage,
      'rows_to_load_all': scrolledRows,
      'load_all_ms': _ms(loadedMs),
      'rows_per_message_all_loaded': perMessageLoaded,
      ..._frameStats(frames),
    });
  }
  await tester.pumpWidget(const SizedBox());
  await _quiet(tester, 200);
  await rig.database.close();
  await h.dispose();
}

/// The group reads of one member, a page at a time as the server answers.
class _Repo implements GroupsRepository {
  _Repo(this.server, this.uid);

  final FakeGroupServer server;
  final String uid;

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async {
    await server.arrive();
    final all = server.list(uid, request);
    if (request.sinceToken.isNotEmpty) return all;
    final from = request.pageToken.isEmpty ? 0 : int.parse(request.pageToken);
    final to = (from + 50).clamp(0, all.messages.length);
    return pb.ListGroupMessagesResponse(
      messages: all.messages.sublist(from, to),
      sinceToken: all.sinceToken,
      nextPageToken: to < all.messages.length ? '$to' : '',
      group: server.groupFor(request.groupId, uid),
    );
  }

  @override
  Future<pb.Group> getGroup(String groupId) async {
    await server.arrive();
    return server.groupFor(groupId, uid);
  }

  @override
  Future<void> markRead(String groupId) => server.arrive();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const NetworkException('not part of the benchmark');
}

Future<void> _group(WidgetTester tester, int n, {required bool count}) async {
  final server = FakeGroupServer();
  final world = GroupWorld(server, vault: true);
  await world.addDevice('alice', 'a1');
  await world.addDevice('bob', 'b1');
  final gid =
      (await world.crypto('a1').createGroup(name: 'Trip', memberIds: ['bob']))
          .id;
  await world.crypto('b1').sync(gid);
  final now = world.clock;
  await _seed(world.session('a1').vault!, '$kVaultGroupChatPrefix$gid', n, now);
  server.seed(gid, [
    for (var i = 0; i < n; i++)
      (
        id: _id(0x1000000 + i),
        sender: i.isOdd ? 'alice' : 'bob',
        at: now.subtract(Duration(minutes: n - i)),
        control: false,
      ),
  ]);
  await world.crypto('a1').sync(gid);
  final chats = GroupChats(
    repository: _Repo(server, 'alice'),
    crypto: world.crypto('a1'),
    canEncrypt: () => true,
    encryptionRequired: () => true,
    newKey: () async => 'unused',
  );
  await chats.open(gid);
  final cipher = world.ciphers['a1']!;
  server.latency = _latency;

  late GroupThreadCubit cubit;
  final paints = <int>[];
  var openRows = 0;
  var requests = 0;
  for (var run = 0; run < _runs; run++) {
    await tester.pumpWidget(const SizedBox());
    await _quiet(tester, 200);
    if (run > 0) await cubit.close();
    final before = cipher.messagesOpened;
    server.requests = 0;
    final clock = Stopwatch()..start();
    cubit = GroupThreadCubit(chats, gid);
    unawaited(cubit.load());
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: GroupThreadScreen(
            ownUserId: 'alice',
            onOpenInfo: () {},
            onBack: () {},
          ),
        ),
      ),
    );
    paints.add(
      await _until(
        tester,
        clock,
        () => _bubbles.evaluate().isNotEmpty,
        'first bubble',
      ),
    );
    requests = server.requests;
    await _quiet(tester);
    openRows = cipher.messagesOpened - before;
  }

  Future<int> incoming(int i) async {
    await world.crypto('b1').sendText(gid, 'new message $i');
    final before = cipher.messagesOpened;
    cubit.onPush();
    await _until(
      tester,
      Stopwatch()..start(),
      () => find.text('new message $i').evaluate().isNotEmpty,
      'the new message',
    );
    await _quiet(tester);
    return cipher.messagesOpened - before;
  }

  final perMessage = await incoming(1);
  server.latency = Duration.zero;
  final beforeScroll = cipher.messagesOpened;
  final loading = Stopwatch()..start();
  while (cubit.state.thread!.nextPageToken.isNotEmpty) {
    await cubit.loadOlder();
  }
  await _quiet(tester, 200);
  final loadedMs = loading.elapsedMicroseconds;
  final scrolledRows = cipher.messagesOpened - beforeScroll;
  final perMessageLoaded = await incoming(2);
  final frames = await _scroll(tester);

  if (count) {
    _record('group', n, {
      'first_paint_ms': _ms(_median(paints)),
      'answers_before_first_paint': requests,
      'rows_on_open': openRows,
      'rows_per_message': perMessage,
      'rows_to_load_all': scrolledRows,
      'load_all_ms': _ms(loadedMs),
      'rows_per_message_all_loaded': perMessageLoaded,
      ..._frameStats(frames),
    });
  }
  await tester.pumpWidget(const SizedBox());
  await cubit.close();
  await _quiet(tester, 200);
  await world.close();
}

Future<void> _inbox(WidgetTester tester) async {
  const chats = 50;
  const messages = 200;
  final h = await PipelineHarness.create();
  final bob = await RigPeer.create('bob');
  h.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
  final now = h.rig.clock.now();
  final ids = [for (var i = 0; i < chats; i++) _id(0xc000 + i)];
  for (final id in ids) {
    await h.offer(id, bob);
  }
  await h.ready();
  for (final id in ids) {
    await _seed(h.rig.device.vault, id, messages, now);
  }
  final port = EncryptedMessagingImpl(h.pipeline);
  final cipher = h.rig.device.cipher;
  final server = _SlowServer(
    conversations: [
      for (var i = 0; i < chats; i++)
        _conversation(i, ids[i], now.subtract(Duration(minutes: i))),
    ],
  );
  final rig = MessagingFlowRig(
    server: server,
    flags: {'messaging', 'graph', 'reports', kFeatureE2eeDm},
  );
  await rig.messagingRepository.refreshConversations(Folder.FOLDER_INBOX);

  final drawn = <int>[];
  var rows = 0;
  final expected = _text(messages - 1);
  for (var run = 0; run < _runs; run++) {
    await tester.pumpWidget(const SizedBox());
    await _quiet(tester, 200);
    final before = cipher.messagesOpened;
    final clock = Stopwatch()..start();
    await rig.pump(
      tester,
      encrypted: port,
      device: FakeEncryptionDevice(),
      settle: false,
    );
    // Every row on the screen shows its newest message.
    drawn.add(
      await _until(
        tester,
        clock,
        () =>
            find.textContaining('Message ${messages - 1}').evaluate().length >=
            5,
        'the previews ("$expected")',
      ),
    );
    await _quiet(tester);
    rows = cipher.messagesOpened - before;
  }
  final before = cipher.messagesOpened;
  await port.previews(ids);
  _record('inbox', chats, {
    'drawn_ms': _ms(_median(drawn)),
    'rows_on_open': rows,
    'rows_per_preview_pass': cipher.messagesOpened - before,
  });
  await tester.pumpWidget(const SizedBox());
  await _quiet(tester, 200);
  await rig.database.close();
  await h.dispose();
}
