import 'dart:async';

import 'package:dzeroth/features/messages/domain/chat_settings.dart';
import 'package:dzeroth/features/messages/domain/chat_settings_writer.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one change at a time; a refused one takes only itself back', () async {
    final writer = ChatSettingsWriter();
    var shown = pb.ChatSettings();
    final sent = <String>[];
    Future<pb.ChatSettings> write(
      String name,
      ChatSettingsChange change,
      Completer<pb.ChatSettings> answer,
    ) => writer.write(
      id: 'c1',
      before: pb.ChatSettings(),
      change: change,
      show: (settings) => shown = settings,
      send: () {
        sent.add(name);
        return answer.future;
      },
    );

    final pin = Completer<pb.ChatSettings>();
    final mute = Completer<pb.ChatSettings>();
    final first = write('pin', const ChatSettingsChange(pinned: true), pin);
    final refused = expectLater(first, throwsStateError);
    final second = write(
      'mute',
      const ChatSettingsChange(mute: ChatMute.CHAT_MUTE_ALWAYS),
      mute,
    );
    await pumpEventQueue();
    expect(sent, ['pin']);
    expect((shown.pinned, shown.muted), (true, true));

    pin.completeError(StateError('refused'));
    await refused;
    await pumpEventQueue();
    expect(sent, ['pin', 'mute']);
    expect((shown.pinned, shown.muted), (false, true));

    mute.complete(pb.ChatSettings(muted: true));
    await second;
    expect((shown.pinned, shown.muted), (false, true));
  });
}
