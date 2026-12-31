import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/speech/speech_audio.dart';
import 'package:dzeroth/core/speech/speech_audio_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dzeroth/speech_audio');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  Future<Object?> Function(MethodCall call) answer = (_) async => null;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return answer(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('16-bit samples become numbers from -1 to 1', () {
    Float32List floats(List<int> bytes) =>
        floatsOfPcm16(Uint8List.fromList(bytes));
    expect(floats([0x00, 0x80, 0x00, 0x40, 0xff, 0x7f]), [
      -1.0,
      0.5,
      closeTo(1, 0.0001),
    ]);
    expect(floats([0x00, 0x40, 0x12]), [0.5], reason: 'half a sample is none');
    expect(floats(const []), isEmpty);
    // A view that starts at an odd byte, as platform channels hand them out.
    expect(
      floatsOfPcm16(Uint8List.sublistView(Uint8List.fromList([9, 0, 0x40]), 1)),
      [0.5],
    );
  });

  test('a recording in memory is decoded', () async {
    answer = (_) async => Uint8List.fromList([0x00, 0x40]);
    final sound = Uint8List.fromList([1, 2, 3]);
    expect(await const ChannelSpeechAudio().ofBytes(sound, 'audio/aac'), [0.5]);
    expect(calls.single.method, 'bytes');
    expect((calls.single.arguments as Map)['sound'], sound);
  });

  test('part of a video is decoded, wherever it is', () async {
    answer = (_) async => Uint8List.fromList([0x00, 0x40]);
    await const ChannelSpeechAudio().ofSource(
      'http://127.0.0.1:4000/x.mp4',
      start: const Duration(seconds: 2),
      length: const Duration(seconds: 3),
    );
    final arguments = calls.single.arguments as Map;
    expect(arguments['source'], 'http://127.0.0.1:4000/x.mp4');
    expect((arguments['startMs'], arguments['lengthMs']), (2000, 3000));
  });

  test('what cannot be read is one error, whatever the cause', () async {
    answer = (_) async => throw PlatformException(code: 'speech_audio');
    await expectLater(
      const ChannelSpeechAudio().ofBytes(Uint8List(1), 'audio/aac'),
      throwsA(isA<SpeechAudioException>()),
    );
    messenger.setMockMethodCallHandler(channel, null); // no such channel: iOS
    await expectLater(
      const ChannelSpeechAudio().ofBytes(Uint8List(1), 'audio/aac'),
      throwsA(isA<SpeechAudioException>()),
    );
  });

  test('given up, it stops the work on the other side', () async {
    final working = Completer<Object?>();
    answer = (call) => switch (call.method) {
      'cancel' => Future(
        () => working.completeError(PlatformException(code: 'speech_audio')),
      ),
      _ => working.future,
    };
    final cancelled = Completer<void>();
    final result = const ChannelSpeechAudio().ofSource(
      '/x.mp4',
      start: Duration.zero,
      length: const Duration(seconds: 1),
      cancelled: cancelled.future,
    );
    final failed = expectLater(result, throwsA(isA<SpeechAudioException>()));
    await Future<void>.delayed(Duration.zero);
    cancelled.complete();
    await failed;
    expect(calls.map((c) => c.method), ['source', 'cancel']);
    expect(
      (calls.last.arguments as Map)['jobId'],
      (calls.first.arguments as Map)['jobId'],
    );
  });
}
