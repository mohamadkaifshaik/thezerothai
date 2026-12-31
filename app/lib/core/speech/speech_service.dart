import 'package:flutter/foundation.dart';

import 'mic_samples.dart';
import 'speech_audio.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_pack_downloader.dart';
import 'speech_pack_store.dart';
import 'speech_packs.dart';
import 'spoken_languages.dart';

/// What the speech features keep on this device.
typedef StoredSpeech = ({
  int bytes,
  List<({SpeechPack pack, int bytes, List<SpeechLanguage> languages})> packs,
});

/// Everything the app needs to turn speech into text, in one place: the engine,
/// the packs it reads, the sound it hears and the languages of the person. One
/// for the whole app (`lib/app/speech_wiring.dart`).
///
/// A screen does not use the parts itself. It opens a `SpeechFlow`.
class SpeechService {
  SpeechService({
    required this.engine,
    required this.audio,
    required this.mic,
    required this.store,
    required SpeechPackDownloader downloader,
    required this.spoken,
  }) : _downloader = downloader;

  final SpeechEngine engine;
  final SpeechAudio audio;
  final MicSamples mic;
  final SpeechPackStore store;
  final SpeechPackDownloader _downloader;
  final SpokenLanguages spoken;

  /// Whether this device can do it; null until [check] found out, which it may
  /// fail to. No speech UI shows before that, or where it cannot.
  final available = ValueNotifier<bool?>(null);

  /// Finds out, unless it can. Loading the engine costs a little, so this waits
  /// until a screen would show something.
  Future<void> check() async {
    if (available.value ?? false) return;
    try {
      available.value = await (_checking ??= engine.supported());
    } on Object {
      // Nobody knows. That is not a no: with a no, captions go to the server.
    } finally {
      _checking = null;
    }
  }

  Future<bool>? _checking;

  /// Whether it was used before: the helpers are here, and a recording can be
  /// listened to. If not, the setup sheet comes first.
  Future<bool> ready() async => (await missing(null)).isEmpty;

  /// What has to be downloaded for [language], the helpers included.
  Future<List<SpeechPack>> missing(SpeechLanguage? language) async => [
    for (final pack in [
      ...kSpeechHelpers,
      if (language != null) speechPackOf(language),
    ])
      if (await store.locate(pack) == null) pack,
  ];

  /// Downloads [packs] one after the other. The progress, 0 to 1, is of all of
  /// them together. Fails with a [SpeechPackException].
  Stream<double> install(List<SpeechPack> packs) async* {
    final all = bytesOf(packs);
    var before = 0;
    for (final pack in packs) {
      await for (final part in _downloader.install(pack)) {
        yield (before + part * pack.bytes) / all;
      }
      before += pack.bytes;
    }
    await _sweep();
  }

  /// What is on this device: a language pack with its languages, and the bytes
  /// of all of it, the helpers included.
  Future<StoredSpeech> stored() async {
    await _sweep();
    final sizes = await store.installed();
    return (
      bytes: sizes.values.fold(0, (sum, bytes) => sum + bytes),
      packs: [
        for (final pack in kSpeechPacks)
          if (sizes[pack.key] case final bytes?)
            (
              pack: pack,
              bytes: bytes,
              languages: [
                for (final language in kSpeechLanguages)
                  if (speechPackOf(language) == pack) language,
              ],
            ),
      ],
    );
  }

  /// Files of an older version of the app: this one never opens them.
  Future<void> _sweep() async {
    final known = {
      for (final pack in [...kSpeechHelpers, ...kSpeechPacks]) pack.key,
    };
    for (final key in (await store.installed()).keys) {
      if (!known.contains(key)) await store.delete(key);
    }
  }

  /// Deletes [pack]; with the last language the helpers go as well.
  Future<void> delete(SpeechPack pack) async {
    // It may have the file open.
    await engine.release();
    await store.delete(pack.key);
    if ((await stored()).packs.isNotEmpty) return;
    for (final helper in kSpeechHelpers) {
      await store.delete(helper.key);
    }
  }

  /// Ends the download of [packs].
  void stop(List<SpeechPack> packs) => packs.forEach(_downloader.stop);

  static int bytesOf(Iterable<SpeechPack> packs) =>
      packs.fold(0, (sum, pack) => sum + pack.bytes);
}
