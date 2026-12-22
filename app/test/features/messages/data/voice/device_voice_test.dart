import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:dzeroth/features/messages/data/voice/device_voice_player.dart';
import 'package:dzeroth/features/messages/data/voice/device_voice_recorder.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:record/record.dart';

class _Recorder extends Mock implements AudioRecorder {}

class _Player extends Mock implements AudioPlayer {}

void main() {
  setUpAll(() {
    registerFallbackValue(const RecordConfig());
    registerFallbackValue(Duration.zero);
    registerFallbackValue(BytesSource(Uint8List(0)));
  });

  group('the microphone', () {
    late _Recorder device;
    late StreamController<RecordState> states;
    late StreamController<Amplitude> levels;
    late StreamController<Uint8List> sound;
    late DeviceVoiceRecorder recorder;

    setUp(() {
      device = _Recorder();
      states = StreamController.broadcast();
      levels = StreamController.broadcast();
      sound = StreamController();
      when(() => device.hasPermission()).thenAnswer((_) async => true);
      when(() => device.onStateChanged()).thenAnswer((_) => states.stream);
      when(() => device.onAmplitudeChanged(any()))
          .thenAnswer((_) => levels.stream);
      when(() => device.startStream(any()))
          .thenAnswer((_) async => sound.stream);
      when(() => device.stop()).thenAnswer((_) async {
        // The last piece comes while it stops.
        sound.add(Uint8List.fromList([4, 5]));
        unawaited(sound.close());
        return null;
      });
      when(() => device.cancel()).thenAnswer((_) async {});
      when(() => device.dispose()).thenAnswer((_) async {});
      recorder = DeviceVoiceRecorder(create: () => device);
    });

    Future<void> wait(int ms) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    test('records mono speech into memory, to its last piece; a call does '
        'not count', () async {
      final ticks = <Duration>[];
      recorder.ticks.listen((t) => ticks.add(t.elapsed));
      expect(await recorder.start(), VoiceStart.recording);
      final config =
          verify(() => device.startStream(captureAny())).captured.single
              as RecordConfig;
      expect(config.encoder, AudioEncoder.aacLc);
      expect(config.numChannels, 1);
      expect(config.bitRate, 24000);
      // Never into a file.
      verifyNever(() => device.start(any(), path: any(named: 'path')));
      states.add(RecordState.record);
      sound.add(Uint8List.fromList([1, 2, 3]));
      levels.add(Amplitude(current: -25, max: 0));
      await wait(750);
      states.add(RecordState.pause);
      await wait(20);
      expect(recorder.interrupted.value, isTrue);
      levels.add(Amplitude(current: 0, max: 0));
      await wait(400);
      final clip = (await recorder.stop())!;
      expect(clip.bytes, [1, 2, 3, 4, 5]);
      expect(clip.mimeType, 'audio/aac');
      expect(clip.duration.inMilliseconds, inInclusiveRange(740, 1050));
      expect(clip.waveform, [128], reason: 'nothing of the pause');
      expect(ticks, hasLength(1));
      verify(() => device.dispose()).called(1);
      expect(await recorder.stop(), isNull);
    });

    test('a slip of the finger is dropped; cancel keeps nothing', () async {
      await recorder.start();
      sound.add(Uint8List(10));
      expect(await recorder.stop(), isNull);
      sound = StreamController();
      await recorder.start();
      await recorder.cancel();
      verify(() => device.cancel()).called(1);
      expect(await recorder.stop(), isNull);
      verify(() => device.dispose()).called(2);
    });

    test('refused, and no microphone', () async {
      when(() => device.hasPermission()).thenAnswer((_) async => false);
      expect(await recorder.start(), VoiceStart.denied);
      verifyNever(() => device.startStream(any()));
      when(() => device.hasPermission()).thenAnswer((_) async => true);
      when(() => device.startStream(any())).thenThrow(Exception('busy'));
      expect(await recorder.start(), VoiceStart.unavailable);
      verify(() => device.dispose()).called(2);
    });
  });

  group('the player', () {
    late List<_Player> made;
    late List<StreamController<Duration>> positions;
    late List<StreamController<void>> ends;
    late DeviceVoicePlayer player;
    Object? fails;

    setUp(() {
      made = [];
      positions = [];
      ends = [];
      fails = null;
      player = DeviceVoicePlayer(
        create: () {
          final p = _Player();
          final position = StreamController<Duration>.broadcast(sync: true);
          final end = StreamController<void>.broadcast(sync: true);
          when(() => p.onPositionChanged).thenAnswer((_) => position.stream);
          when(() => p.onPlayerComplete).thenAnswer((_) => end.stream);
          when(() => p.play(any(), position: any(named: 'position')))
              .thenAnswer((_) async {
                if (fails case final fails?) throw fails;
              });
          for (final call in [p.pause, p.resume, p.dispose]) {
            when(call).thenAnswer((_) async {});
          }
          when(() => p.seek(any())).thenAnswer((_) async {});
          made.add(p);
          positions.add(position);
          ends.add(end);
          return p;
        },
      );
    });

    test('plays from memory, pauses, goes on, seeks, and is empty at the '
        'end', () async {
      final bytes = Uint8List.fromList([1, 2]);
      await player.play('a', bytes, 'audio/aac');
      final source =
          verify(() => made.single.play(captureAny(), position: null))
                  .captured
                  .single
              as BytesSource;
      expect(source.bytes, bytes);
      expect(source.mimeType, 'audio/aac');
      positions.single.add(const Duration(seconds: 2));
      expect(player.state.value.position, const Duration(seconds: 2));
      await player.pause();
      expect(player.state.value.playing, isFalse);
      // A late report does not start the clock again.
      positions.single.add(const Duration(seconds: 3));
      expect(player.state.value.position, const Duration(seconds: 2));
      await player.play('a', bytes, 'audio/aac');
      expect(player.state.value.playing, isTrue);
      verify(() => made.single.resume()).called(1);
      await player.play(
        'a',
        bytes,
        'audio/aac',
        from: const Duration(seconds: 5),
      );
      verify(() => made.single.seek(const Duration(seconds: 5))).called(1);
      ends.single.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(player.state.value.id, '');
      verify(() => made.single.dispose()).called(1);
    });

    test(
      'another one stops the first; one it cannot play is an error',
      () async {
        await player.play('a', Uint8List(1), 'audio/aac');
        await player.play('b', Uint8List(1), 'audio/webm');
        verify(() => made.first.dispose()).called(1);
        // The first one's last words are not the second's.
        positions.first.add(const Duration(seconds: 9));
        ends.first.add(null);
        expect(player.state.value.id, 'b');
        expect(player.state.value.position, Duration.zero);
        fails = Exception('format');
        await expectLater(
          player.play('c', Uint8List(1), 'audio/ogg'),
          throwsException,
        );
        expect(player.state.value.id, '');
      },
    );
  });

  test('the waveform keeps the loudest of each stretch', () {
    expect(waveformOf([]), isEmpty);
    expect(waveformOf([0.5]), [128]);
    expect(waveformOf([0, 1, 0, 0.2], bars: 2), [255, 51]);
    expect(waveformOf(List.filled(3000, 0.1)), hasLength(48));
    expect(levelOfDecibels(-160), 0);
    expect(levelOfDecibels(double.negativeInfinity), 0);
    expect(levelOfDecibels(-25), 0.5);
    expect(levelOfDecibels(0), 1);
  });
}
