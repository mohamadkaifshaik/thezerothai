import 'dart:async';

import 'package:dzeroth/features/messages/domain/chat_settings.dart';
import 'package:dzeroth/features/messages/domain/chat_settings_writer.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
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
    final archive = Completer<pb.ChatSettings>();
    final first = write('pin', const ChatSettingsChange(pinned: true), pin);
    final refused = expectLater(first, throwsStateError);
    final second = write(
      'archive',
      const ChatSettingsChange(archived: true),
      archive,
    );
    await pumpEventQueue();
    expect(sent, ['pin']);
    expect((shown.pinned, shown.archived), (true, true));

    pin.completeError(StateError('refused'));
    await refused;
    await pumpEventQueue();
    expect(sent, ['pin', 'archive']);
    expect((shown.pinned, shown.archived), (false, true));

    archive.complete(pb.ChatSettings(archived: true));
    await second;
    expect((shown.pinned, shown.archived), (false, true));
  });
}
