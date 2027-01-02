import 'dart:async';

import 'package:flutter/foundation.dart';

import 'speech_choice.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_pack_store.dart';
import 'speech_packs.dart';
import 'speech_segment.dart';
import 'speech_segments.dart';
import 'speech_service.dart';

/// Where one recording is on its way to text. `SpeechFlowView` draws each.
sealed class SpeechFlowState {
  const SpeechFlowState();
}

/// Nothing was asked for.
class SpeechIdle extends SpeechFlowState {
  const SpeechIdle();
}

/// It listens and writes; [done] from 0 to 1.
class SpeechWorking extends SpeechFlowState {
  const SpeechWorking(this.done);
  final double done;
}

/// Which language is it? [suggestions] first.
class SpeechAsks extends SpeechFlowState {
  const SpeechAsks(this.suggestions);
  final List<SpeechLanguage> suggestions;
}

/// It is in [language], which is not on this device: [bytes] to download, if
/// the person wants to.
class SpeechNeedsPack extends SpeechFlowState {
  const SpeechNeedsPack(this.language, this.bytes);
  final SpeechLanguage language;
  final int bytes;
}

class SpeechDownloading extends SpeechFlowState {
  const SpeechDownloading(this.language, this.done);
  final SpeechLanguage language;
  final double done;
}

/// It is in the language [name], which cannot be written.
class SpeechCannot extends SpeechFlowState {
  const SpeechCannot(this.name);
  final String name;
}

/// Nobody speaks in it.
class SpeechNothing extends SpeechFlowState {
  const SpeechNothing();
}

class SpeechDone extends SpeechFlowState {
  const SpeechDone(this.language, this.words);
  final SpeechLanguage language;
  final List<SpeechWord> words;
}

enum SpeechFailure { offline, noSpace, other }

class SpeechFailed extends SpeechFlowState {
  const SpeechFailed(this.problem);
  final SpeechFailure problem;
}

/// What the recording belongs to is gone. Nothing of it may show.
class SpeechGone extends SpeechFlowState {
  const SpeechGone();
}

/// What a [SpeechFlow] knows and keeps about the place of its recording.
abstract interface class SpeechMemory {
  /// The language the person last chose there.
  Future<SpeechLanguage?> language();
  Future<void> setLanguage(SpeechLanguage language);

  /// Keeps what was said. False when it must not be shown, because what it
  /// belongs to is gone meanwhile.
  Future<bool> keep(SpeechLanguage language, List<SpeechWord> words);
}

/// Remembers nothing: the caller takes the words from [SpeechDone].
class NoSpeechMemory implements SpeechMemory {
  const NoSpeechMemory();

  @override
  Future<SpeechLanguage?> language() async => null;

  @override
  Future<void> setLanguage(SpeechLanguage language) async {}

  @override
  Future<bool> keep(SpeechLanguage language, List<SpeechWord> words) async =>
      true;
}

/// Takes one recording from sound to text and holds where it is.
///
/// The rules are the same wherever somebody speaks, so there is one of these for
/// a voice message, a recording that is not sent yet, a video in a chat and a
/// video of a post:
///
/// 1. Is there speech at all? If not, nothing is downloaded.
/// 2. Which language? `chooseSpeechLanguage` decides, or the person is asked.
/// 3. Is that language here? If not, the person is asked before a download.
/// 4. It is written down, and kept.
///
/// Everything can be stopped ([cancel]) and tried again ([retry]).
class SpeechFlow extends ValueNotifier<SpeechFlowState> {
  /// [sound]: the recording, mono at 16 kHz. Read once, when first needed; it
  /// may give up once `cancelled` completes. [limits]: how long a segment may
  /// get.
  SpeechFlow(
    this._speech, {
    required Future<Float32List> Function(Future<void> cancelled) sound,
    required SpeechMemory memory,
    this.limits = kSentenceLimits,
  }) : _sound = sound,
       _memory = memory,
       super(const SpeechIdle());

  final SpeechService _speech;
  final Future<Float32List> Function(Future<void> cancelled) _sound;
  final SpeechMemory _memory;
  final SpeechLimits limits;

  /// Less speech than this is a cough, or a door.
  static const _leastSpeechMs = 300;

  /// Counts what was begun. Work whose number is no longer this one was
  /// stopped, and says nothing more.
  int _run = 0;
  bool _closed = false;

  Float32List? _pcm;
  Completer<void>? _reading;
  List<SpeechPack> _packs = const [];

  /// The engine at work, and what waits for it: both end when it is stopped.
  StreamSubscription<SpeechProgress>? _writing;
  Completer<void>? _written;

  /// What [retry] does.
  Future<void> Function()? _again;

  /// Whether something goes on that would be lost if this were closed now.
  bool get busy => value is SpeechWorking || value is SpeechDownloading;

  /// Counts the texts. A segment of an older one (`SpeechSegment.id` begins
  /// with the count) is over, and nothing of it may show.
  int get take => _take;
  int _take = 0;

  /// The segments of this [take] so far.
  List<SpeechSegment> get said => _said;
  List<SpeechSegment> _said = const [];
  final _segments = StreamController<SpeechSegment>.broadcast();

  /// What is said, as it is written down: first what is there already, then
  /// every segment that is new or has changed. Any number may listen; nobody
  /// has to.
  late final Stream<SpeechSegment> segments = Stream.multi((out) {
    _said.forEach(out.add);
    final sub = _segments.stream.listen(out.add, onDone: out.close);
    out.onCancel = sub.cancel;
  }, isBroadcast: true);

  void _tell(
    SpeechLanguage language,
    List<SpeechWord> words, {
    bool done = false,
  }) {
    if (_closed) return;
    final before = _said;
    _said = segmentsOf(
      words,
      take: _take,
      language: language.code,
      done: done,
      limits: limits,
    );
    for (final (i, segment) in _said.indexed) {
      if (i >= before.length || before[i] != segment) _segments.add(segment);
    }
  }

  /// The text so far is over.
  void _forget() {
    _take++;
    _said = const [];
  }

  /// Shows what was written down before.
  void show(SpeechLanguage language, List<SpeechWord> words) {
    _forget();
    _tell(language, words, done: true);
    value = SpeechDone(language, words);
  }

  /// From the sound to the text. [chosen]: the person said the language, for
  /// this recording and those after it in the same place.
  Future<void> start([SpeechLanguage? chosen]) =>
      _do(() => start(chosen), (run) async {
        if (chosen != null) {
          await _memory.setLanguage(chosen);
          return _write(run, chosen);
        }
        _say(run, const SpeechWorking(0));
        final heard = await _speech.engine.listen(await _read());
        if (_over(run)) return;
        if (heard.speechMs < _leastSpeechMs) {
          return _say(run, const SpeechNothing());
        }
        final choice = chooseSpeechLanguage(
          guesses: heard.guesses,
          chatLanguage: await _memory.language(),
          spoken: await _speech.spoken.read(),
        );
        return switch (choice) {
          UseLanguage(:final language) => _write(run, language),
          AskLanguage(:final suggestions) => _say(run, SpeechAsks(suggestions)),
          LanguageUnsupported(:final name) => _say(run, SpeechCannot(name)),
        };
      });

  /// The first use on this device: downloads the helpers and [language], which
  /// becomes the first of the person's languages, and goes on.
  Future<void> setUp(SpeechLanguage language) =>
      _do(() => setUp(language), (run) async {
        final spoken = await _speech.spoken.read();
        await _speech.spoken.write({language, ...spoken}.toList());
        if (await _download(run, language)) await start();
      });

  /// The person wants the pack [SpeechNeedsPack] named.
  Future<void> download() async {
    if (value case SpeechNeedsPack(:final language)) return _get(language);
  }

  Future<void> _get(SpeechLanguage language) =>
      _do(() => _get(language), (run) async {
        if (await _download(run, language)) await _write(run, language);
      });

  Future<void> retry() async => _again?.call();

  /// Stops whatever goes on. A download is thrown away.
  void cancel() {
    if (!busy) return;
    _stop();
    value = const SpeechIdle();
  }

  Future<Float32List> _read() async {
    if (_pcm case final pcm?) return pcm;
    final reading = _reading = Completer<void>();
    return _pcm = await _sound(reading.future);
  }

  /// Stops everything and forgets the sound and the words, as if nothing had
  /// been asked for.
  void reset() {
    _stop();
    _pcm = null;
    _again = null;
    value = const SpeechIdle();
  }

  void _stop() {
    _run++;
    _forget();
    if (_reading case final reading? when !reading.isCompleted) {
      reading.complete();
    }
    unawaited(_writing?.cancel());
    _writing = null;
    if (_written case final written? when !written.isCompleted) {
      written.complete();
    }
    _speech.stop(_packs);
    _packs = const [];
  }

  /// Runs [work] and turns what goes wrong into a state. [again]: the same once
  /// more.
  Future<void> _do(
    Future<void> Function() again,
    Future<void> Function(int run) work,
  ) async {
    if (_closed) return;
    if (busy) _stop();
    _forget();
    final run = ++_run;
    _again = again;
    try {
      await work(run);
    } on SpeechPackException catch (e) {
      if (!_over(run)) _forget();
      _say(run, switch (e.problem) {
        SpeechPackProblem.stopped => const SpeechIdle(),
        SpeechPackProblem.noSpace => const SpeechFailed(SpeechFailure.noSpace),
        _ => const SpeechFailed(SpeechFailure.offline),
      });
    } on Object {
      // Never the error itself: it may carry what was read.
      if (!_over(run)) _forget();
      _say(run, const SpeechFailed(SpeechFailure.other));
    }
  }

  bool _over(int run) => _closed || run != _run;

  void _say(int run, SpeechFlowState state) {
    if (!_over(run)) value = state;
  }

  /// False when it was stopped.
  Future<bool> _download(int run, SpeechLanguage language) async {
    final packs = await _speech.missing(language);
    if (_over(run)) return false;
    _packs = packs;
    _say(run, SpeechDownloading(language, 0));
    await for (final done in _speech.install(packs)) {
      if (_over(run)) return false;
      _say(run, SpeechDownloading(language, done));
    }
    if (_over(run)) return false;
    _packs = const [];
    return true;
  }

  Future<void> _write(int run, SpeechLanguage language) async {
    final missing = await _speech.missing(language);
    if (missing.isNotEmpty) {
      final bytes = SpeechService.bytesOf(missing);
      return _say(run, SpeechNeedsPack(language, bytes));
    }
    _say(run, const SpeechWorking(0));
    final pcm = await _read();
    if (_over(run)) return;
    var words = const <SpeechWord>[];
    final written = _written = Completer<void>();
    _writing = _speech.engine
        .transcribe(pcm, language)
        .listen(
          (progress) {
            words = progress.words;
            if (!_over(run)) _tell(language, words);
            _say(run, SpeechWorking(progress.done));
          },
          onError: (Object e) {
            if (!written.isCompleted) written.completeError(e);
          },
          onDone: () {
            if (!written.isCompleted) written.complete();
          },
          cancelOnError: true,
        );
    await written.future;
    if (_over(run)) return;
    _writing = null;
    if (words.isEmpty) return _say(run, const SpeechNothing());
    final kept = await _memory.keep(language, words);
    if (_over(run)) return;
    kept ? _tell(language, words, done: true) : _forget();
    _say(run, kept ? SpeechDone(language, words) : const SpeechGone());
  }

  @override
  void dispose() {
    _closed = true;
    _stop();
    unawaited(_segments.close());
    super.dispose();
  }
}
