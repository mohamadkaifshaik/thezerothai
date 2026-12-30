import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/chat_files.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/chat_videos.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/message_actions.dart';
import 'package:dzeroth/features/messages/domain/message_replies.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/domain/message_pins.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/thread/forward_messages.dart';
import 'package:dzeroth/features/messages/presentation/thread/message_menu.dart';
import 'package:dzeroth/features/messages/presentation/thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_composer.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../support/fakes/fake_chat_files.dart';
import '../../support/fakes/fake_chat_media.dart';
import '../../support/fakes/fake_encrypted_messaging.dart';
import '../../support/fakes/fake_encryption_device.dart';
import '../../support/fakes/fake_voice.dart';
import '../../support/fakes/scheduled_flags.dart';
import '../../support/fixtures/thread_test_support.dart';
import '../../support/helpers/screen_golden.dart';
import '../../support/rigs/messaging_flow_rig.dart';
import 'groups/fake_group_chats.dart';

// How a one-to-one chat and a group look (messages plan P1.1b): the same
// scripted chat on both screens. See `screen_golden.dart` for where the
// pictures are compared and how to renew them.

String _id(int n) => n.toRadixString(16).padLeft(32, '0');

/// Today at 13:42, so that no picture depends on the day it is made.
final DateTime _now = () {
  final today = DateTime.now();
  return DateTime(today.year, today.month, today.day, 13, 42);
}();
DateTime _yesterday(int hour, int minute) =>
    DateTime(_now.year, _now.month, _now.day - 1, hour, minute);
DateTime _today(int hour, int minute) =>
    DateTime(_now.year, _now.month, _now.day, hour, minute);

const _long =
    'The new place by the river. They hold the table for fifteen minutes, so '
    'tell me if you are late';
const _thumb = [ReactionSummary(emoji: '👍', count: 1, mine: true)];

typedef _Look = ({
  String name,
  Size size,
  Brightness brightness,
  TextDirection direction,
  double text,
});

const List<_Look> _looks = [
  (
    name: 'phone_light',
    // Tall enough for the whole chat, its first day and note included.
    size: Size(390, 1400),
    brightness: Brightness.light,
    direction: TextDirection.ltr,
    text: 1,
  ),
  (
    name: 'phone_dark',
    size: Size(390, 844),
    brightness: Brightness.dark,
    direction: TextDirection.ltr,
    text: 1,
  ),
  (
    name: 'phone_rtl',
    size: Size(390, 844),
    brightness: Brightness.light,
    direction: TextDirection.rtl,
    text: 1,
  ),
  (
    name: 'phone_text_200',
    size: Size(390, 844),
    brightness: Brightness.light,
    direction: TextDirection.ltr,
    text: 2,
  ),
  (
    name: 'tablet_dark',
    size: Size(700, 900),
    brightness: Brightness.dark,
    direction: TextDirection.ltr,
    text: 1,
  ),
  (
    name: 'desktop_light',
    size: Size(1300, 1300),
    brightness: Brightness.light,
    direction: TextDirection.ltr,
    text: 1,
  ),
];

final _pinned = [
  PinnedMessage(messageId: _id(3), line: _long),
  PinnedMessage(messageId: _id(4), line: 'I booked it for four'),
];

EncryptedThread _oneToOne({List<PinnedMessage> pinned = const []}) {
  DecryptedMessage m(
    int n,
    DateTime at,
    String text, {
    bool mine = false,
    ReplyQuote? quote,
    bool edited = false,
    List<ReactionSummary> reactions = const [],
    EncryptedMessageState state = EncryptedMessageState.visible,
    SendProgress progress = SendProgress.delivered,
    SendProblem problem = SendProblem.none,
    String? id,
  }) => DecryptedMessage(
    id: id ?? _id(n),
    at: at.toUtc(),
    mine: mine,
    text: text,
    state: state,
    deliveryState: 2,
    editedAt: edited ? at.toUtc() : null,
    reactions: reactions,
    progress: progress,
    problem: problem,
    forwarded: pinned.isNotEmpty && (n == 3 || n == 7),
    replyToMessageId: quote?.messageId ?? '',
    quote: quote,
  );
  return EncryptedThread(
    conversationId: kThreadId,
    pinned: pinned,
    security: const ConversationSecurity(
      state: ConversationEncryptionState.ready,
    ),
    entries: [
      m(
        11,
        _today(13, 40),
        'Not this one',
        mine: true,
        id: 'local-2',
        progress: SendProgress.notSent,
        problem: SendProblem.retryable,
      ),
      m(
        10,
        _today(13, 39),
        'On my way',
        mine: true,
        id: 'local-1',
        progress: SendProgress.waiting,
      ),
      m(7, _today(13, 32), 'See you at seven', mine: true),
      m(
        9,
        _today(13, 30),
        'That was the wrong link',
        quote: ReplyQuote(messageId: _id(90), kind: ReplyQuoteKind.gone),
      ),
      m(
        8,
        _today(13, 2),
        'Perfect',
        mine: true,
        edited: true,
        quote: ReplyQuote(
          messageId: _id(3),
          kind: ReplyQuoteKind.text,
          text: _long,
        ),
      ),
      m(6, _today(13, 0), '', state: EncryptedMessageState.removed),
      SystemLineEntry(
        id: 'line-1',
        at: _today(12, 0).toUtc(),
        kind: SystemLineKind.disappearingTimerChanged,
        side: LineSide.mine,
      ),
      m(4, _yesterday(18, 21), 'I booked it for four', reactions: _thumb),
      m(3, _yesterday(18, 20), _long),
      m(2, _yesterday(18, 5), 'Are you coming on Friday?', mine: true),
      m(1, _yesterday(18, 4), 'Hey'),
    ],
  );
}

GroupThread _group({bool forwarded = false}) {
  GroupThreadItem m(
    int n,
    DateTime at,
    String text, {
    String from = 'u-sam',
    String replyTo = '',
    bool edited = false,
    List<ReactionSummary> reactions = const [],
    GroupItemKind kind = GroupItemKind.text,
    int? timer,
  }) => GroupThreadItem(
    message: pb.GroupMessage(
      id: _id(n),
      groupId: kGroupId,
      senderId: from,
      fromSelf: from == kOwnId,
      createdAt: Timestamp.fromDateTime(at.toUtc()),
      event: GroupEventKind.GROUP_EVENT_KIND_TEXT,
      encrypted: true,
    ),
    kind: kind,
    text: text,
    replyToMessageId: replyTo,
    edited: edited,
    reactions: reactions,
    timerSeconds: timer,
    forwarded: forwarded && (n == 3 || n == 7),
  );
  return GroupThread(
    group: aGroup(encrypted: true, name: 'Friday dinner'),
    items: [
      m(1, _yesterday(18, 4), 'Hey', from: 'u-ada'),
      m(2, _yesterday(18, 5), 'Are you coming on Friday?', from: kOwnId),
      m(3, _yesterday(18, 20), _long),
      m(4, _yesterday(18, 21), 'I booked it for four', reactions: _thumb),
      m(
        5,
        _today(12, 0),
        '',
        from: kOwnId,
        kind: GroupItemKind.system,
        timer: 604800,
      ),
      m(6, _today(13, 0), '', kind: GroupItemKind.unsent),
      m(
        8,
        _today(13, 2),
        'Perfect',
        from: kOwnId,
        edited: true,
        replyTo: _id(3),
      ),
      m(
        9,
        _today(13, 30),
        'That was the wrong link',
        from: 'u-ada',
        replyTo: _id(90),
      ),
      m(7, _today(13, 32), 'See you at seven', from: kOwnId),
    ],
    originals: {_id(90): null},
    queue: GroupQueue(
      messages: [
        GroupOutgoing(
          localId: 'local-1',
          text: 'On my way',
          at: _today(13, 39).toUtc(),
          progress: SendProgress.waiting,
        ),
        GroupOutgoing(
          localId: 'local-2',
          text: 'Not this one',
          at: _today(13, 40).toUtc(),
          progress: SendProgress.notSent,
          problem: SendProblem.retryable,
        ),
      ],
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadScreenFonts();
    WidgetsApp.debugAllowBannerOverride = false;
  });
  tearDownAll(() => WidgetsApp.debugAllowBannerOverride = true);

  late FakeChatMedia media;
  late FakeVoiceRecorder mic;
  late FakeVoicePlayer player;
  // Photos and voice messages can be sent.
  var voice = false;
  // Messages are forwarded and pinned.
  var pins = false;
  setUp(() {
    media = FakeChatMedia(now: () => _today(13, 41));
    mic = FakeVoiceRecorder();
    player = FakeVoicePlayer();
    voice = false;
    pins = false;
  });
  tearDown(() => media.sends.clearSession());
  List<RepositoryProvider<dynamic>> providers() => [
    RepositoryProvider<ChatImages>.value(value: media.images),
    RepositoryProvider<ChatMediaSends>.value(value: media.sends),
    if (voice) ...[
      RepositoryProvider<VoiceRecorder>.value(value: mic),
      RepositoryProvider<VoicePlayer>.value(value: player),
      RepositoryProvider<ChatFilePicker>.value(value: FakeFilePicker()),
      RepositoryProvider<ChatFileSaver>.value(value: FakeFileSaver()),
    ],
  ];
  Set<String> flags() => {
    'messaging',
    'graph',
    'reports',
    kFeatureE2eeDm,
    kFeatureDmReplies,
    if (pins) ...[kFeatureMessageForward, kFeatureMessagePin, kFeatureGroups],
    if (voice) ...[
      kFeatureChatMedia,
      kFeatureChatVoice,
      kFeatureChatFiles,
      kFeatureChatVideo,
    ],
  };

  Future<void> pumpOneToOne(WidgetTester tester, _Look look) async {
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    port.setThread(
      ThreadRef.conversation(kThreadId),
      _oneToOne(pinned: pins ? _pinned : const []),
    );
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    server.messages[kThreadId] = [];
    final rig = MessagingFlowRig(server: server, flags: flags());
    await rig.pump(
      tester,
      size: look.size,
      brightness: look.brightness,
      textDirection: look.direction,
      textScale: look.text,
      encrypted: port,
      device: FakeEncryptionDevice(),
      extraProviders: providers(),
      page: ThreadScreen(
        conversationId: kThreadId,
        composerBuilder: (_, _) => const MessageComposer(),
        now: _now,
      ),
    );
  }

  Future<void> pumpGroup(WidgetTester tester, _Look look) async {
    final chats = FakeGroupChats()
      ..thread = _group(forwarded: pins)
      ..stored = [aGroup(encrypted: true, name: 'Friday dinner')]
      ..pins = pins ? _pinned : const [];
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = look.size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: providers(),
        child: MaterialApp(
          theme: buildAppTheme(brightness: look.brightness),
          builder: (context, child) => Directionality(
            textDirection: look.direction,
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(look.text)),
              child: child!,
            ),
          ),
          home: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags(flags()),
            child: BlocProvider.value(
              value: cubit..load(),
              child: GroupThreadScreen(
                ownUserId: kOwnId,
                onOpenInfo: () {},
                onBack: () {},
                now: () => _now,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('forward to', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: ForwardPicker(
            targets: [
              for (final n in ['Sam Reyes', 'Ada Novak', 'Lin Zhou'])
                ForwardTarget(scope: ChatScope.conversation(n), name: n),
              const ForwardTarget(
                scope: ChatScope.group('g'),
                name: 'Friday dinner',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ada Novak'));
    await tester.pumpAndSettle();
    await expectScreenGolden(tester, 'forward_picker');
  });

  for (final (chat, pump) in [
    ('one_to_one', pumpOneToOne),
    ('group', pumpGroup),
  ]) {
    for (final look in _looks) {
      testWidgets('$chat, ${look.name}', (tester) async {
        await pump(tester, look);
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, '${chat}_${look.name}');
      });
    }

    testWidgets('$chat, the menu of an own message', (tester) async {
      await pump(tester, _looks.first);
      await tester.longPress(find.byKey(ValueKey('bubble-${_id(8)}')));
      await tester.pumpAndSettle();
      await expectScreenGolden(tester, '${chat}_menu');
    });

    testWidgets('$chat, two selected', (tester) async {
      await pump(tester, _looks.first);
      await tester.longPress(find.byKey(ValueKey('bubble-${_id(8)}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(messageActionKey(MessageAction.select)));
      await tester.pumpAndSettle();
      await tester.tapAt(
        tester.getCenter(find.byKey(ValueKey('bubble-${_id(7)}'))),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${chat}_selected');
    });

    testWidgets('$chat, pinned and forwarded', (tester) async {
      pins = true;
      await pump(tester, _looks[1]);
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${chat}_pinned');
      await tester.longPress(find.byKey(ValueKey('bubble-${_id(7)}')));
      await tester.pumpAndSettle();
      await expectScreenGolden(tester, '${chat}_pinned_menu');
    });

    testWidgets('$chat, photos on their way', (tester) async {
      await pump(tester, _looks.first);
      final scope = chat == 'group'
          ? ChatScope.group(kGroupId)
          : ChatScope.conversation(kThreadId);
      media.api.uploads.addAll([
        (_) => throw const ValidationException('no'),
        (told) {
          told?.call(0.6);
          return Completer<void>().future;
        },
      ]);
      await media.sends.add(scope, testPhoto(20), caption: 'The river');
      await tester.pump();
      await media.sends.add(scope, testPhoto(140));
      await media.sends.add(scope, testPhoto(260, width: 300, height: 400));
      await tester.pump();
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${chat}_photos_sending');
    });

    testWidgets('$chat, voice messages', (tester) async {
      voice = true;
      await pump(tester, _looks[1]);
      final scope = chat == 'group'
          ? ChatScope.group(kGroupId)
          : ChatScope.conversation(kThreadId);
      VoiceClip clip(int seconds) => VoiceClip(
        bytes: Uint8List(100),
        mimeType: 'audio/aac',
        duration: Duration(seconds: seconds),
        waveform: Uint8List.fromList([
          for (var i = 0; i < 48; i++)
            (127 + 120 * math.sin(i / 3) * math.cos(i / 11)).round(),
        ]),
      );
      media.api.uploads.add((_) => throw const ChatImageException('no'));
      await media.sends.addVoice(scope, clip(7));
      await tester.pump();
      media.api.uploads.add((told) {
        told?.call(0.3);
        return Completer<void>().future;
      });
      await media.sends.addVoice(scope, clip(72));
      await tester.pump();
      player.state.value = const VoicePlayback(
        id: 'local-photo-0',
        playing: true,
        position: Duration(seconds: 3),
      );
      await tester.tap(find.byKey(MessageInputBar.recordKey));
      await tester.pump();
      for (var i = 0; i < 60; i++) {
        mic.tick(
          Duration(milliseconds: 100 * i),
          0.5 + 0.45 * math.sin(i / 2) * math.cos(i / 9),
        );
      }
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${chat}_voice');
    });

    testWidgets('$chat, files, and what can be attached', (tester) async {
      voice = true;
      await pump(tester, _looks[1]);
      final scope = chat == 'group'
          ? ChatScope.group(kGroupId)
          : ChatScope.conversation(kThreadId);
      Future<void> add(String name, int size, {String caption = ''}) =>
          media.sends.addFile(
            scope,
            name: name,
            mimeType: 'application/pdf',
            length: size,
            read: (from, to) async => Uint8List(to - from),
            caption: caption,
          );
      media.api.uploads.addAll([
        (_) => throw const ChatImageException('no'),
        (told) {
          told?.call(0.7);
          return Completer<void>().future;
        },
      ]);
      await add('Menu.pdf', 84000, caption: 'The menu');
      await tester.pump();
      await add('Friday dinner, everyone and what they eat.pdf', 2345678);
      await tester.pump();
      await tester.tap(find.byKey(MessageInputBar.attachKey));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${chat}_files');
    });

    testWidgets('$chat, a video on its way', (tester) async {
      voice = true;
      await pump(tester, _looks[1]);
      final scope = chat == 'group'
          ? ChatScope.group(kGroupId)
          : ChatScope.conversation(kThreadId);
      PreparedChatVideo video(int hue) => PreparedChatVideo(
        video: Uint8List(1000),
        poster: testPhoto(hue).fullBytes,
        width: 1280,
        height: 960,
        duration: const Duration(seconds: 72),
        blurhash: '',
      );
      media.api.uploads.addAll([
        (_) => throw const ChatImageException('no'),
        (told) {
          told?.call(0.35);
          return Completer<void>().future;
        },
      ]);
      await media.sends.addVideo(scope, video(20), caption: 'The river');
      await tester.pump();
      await media.sends.addVideo(scope, video(200));
      await tester.pump();
      await tester.pump();
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${chat}_video');
    });

    testWidgets('$chat, editing', (tester) async {
      final look = _looks[1];
      await pump(tester, look);
      final edit = find.byKey(messageActionKey(MessageAction.edit));
      await tester.longPress(find.byKey(ValueKey('bubble-${_id(7)}')));
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await expectScreenGolden(tester, '${chat}_edit');
    });

    testWidgets('$chat, scrolled up', (tester) async {
      await pump(tester, _looks[1]);
      await tester.drag(
        find.byKey(ValueKey('bubble-${_id(8)}')),
        const Offset(0, 360),
      );
      await tester.pumpAndSettle();
      await expectScreenGolden(tester, '${chat}_scrolled');
    });

    testWidgets('$chat, under a mouse', (tester) async {
      await pump(tester, _looks.last);
      final bubble = find.byKey(ValueKey('bubble-${_id(9)}'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(bubble));
      await tester.pumpAndSettle();
      await expectScreenGolden(tester, '${chat}_hover');
      await tester.tap(find.byKey(MessageBubble.moreKey));
      await tester.pumpAndSettle();
      await expectScreenGolden(tester, '${chat}_menu_mouse');
    });
  }
}
