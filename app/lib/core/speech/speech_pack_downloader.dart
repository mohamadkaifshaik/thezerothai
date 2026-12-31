import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'speech_pack_store.dart';
import 'speech_packs.dart';

/// Gets packs from our bucket into the [SpeechPackStore].
///
/// Only a tap of the person starts a download. Once started it goes on, whoever
/// watches, until it is done, fails or is [stop]ped. A file whose hash is not
/// the one in the app is thrown away.
class SpeechPackDownloader {
  SpeechPackDownloader({
    required SpeechPackStore store,
    required Uri base,
    required http.Client client,
  }) : _store = store,
       _base = base,
       _client = client;

  final SpeechPackStore _store;

  /// The folder of the files, with a `/` at its end.
  final Uri _base;

  /// A plain client: no token of ours goes to the bucket.
  final http.Client _client;

  /// How long the connection may say nothing.
  static const _silence = Duration(seconds: 30);

  final _jobs = <String, _Job>{};

  bool running(SpeechPack pack) => _jobs.containsKey(pack.key);

  /// How much of [pack] is here, 0 to 1; done after 1. Fails with a
  /// [SpeechPackException]. Joins a download that already runs.
  Stream<double> install(SpeechPack pack) async* {
    // One that was stopped has to let go of its file first.
    while (_jobs[pack.key]?.isStopped ?? false) {
      await _jobs[pack.key]!.over;
    }
    final job = _jobs[pack.key] ??= _start(pack);
    yield job.done;
    yield* job.progress.stream;
    await job.finished;
    yield 1;
  }

  /// Ends the download of [pack] and keeps nothing of it.
  void stop(SpeechPack pack) => _jobs[pack.key]?.stop();

  _Job _start(SpeechPack pack) {
    final job = _Job();
    job.finished = _run(pack, job).whenComplete(() {
      _jobs.remove(pack.key);
      unawaited(job.progress.close());
    });
    // Whoever watches hears of it; nobody watching is no error of the app.
    job.finished.ignore();
    return job;
  }

  Future<void> _run(SpeechPack pack, _Job job) async {
    if (await _store.locate(pack) != null) return;
    try {
      final response = await _client
          .send(
            http.AbortableRequest(
              'GET',
              _base.resolve(pack.file),
              abortTrigger: job.stopped,
            ),
          )
          .timeout(_silence);
      if (response.statusCode != 200) {
        throw const SpeechPackException(SpeechPackProblem.offline);
      }
      await _store.write(pack, _checked(pack, response.stream, job));
    } on SpeechPackException {
      rethrow;
    } on http.RequestAbortedException {
      throw const SpeechPackException(SpeechPackProblem.stopped);
    } on FormatException {
      // It does not even unzip.
      throw const SpeechPackException(SpeechPackProblem.damaged);
    } on Object {
      throw const SpeechPackException(SpeechPackProblem.offline);
    }
    for (final key in (await _store.installed()).keys) {
      if (key != pack.key && _isOf(pack, key)) await _store.delete(key);
    }
  }

  static bool _isOf(SpeechPack pack, String key) =>
      key.length == pack.key.length && key.startsWith('${pack.id}-');

  /// [bytes] as they come, with an error at the end, which makes the store
  /// throw them away, unless they are exactly those of [pack].
  static Stream<List<int>> _checked(
    SpeechPack pack,
    Stream<List<int>> bytes,
    _Job job,
  ) async* {
    final hash = _Hash();
    final into = sha256.startChunkedConversion(hash);
    var got = 0;
    await for (final chunk in bytes.timeout(_silence)) {
      if (job.isStopped) {
        throw const SpeechPackException(SpeechPackProblem.stopped);
      }
      got += chunk.length;
      if (got > pack.bytes) {
        throw const SpeechPackException(SpeechPackProblem.damaged);
      }
      into.add(chunk);
      // The last step belongs to the check below.
      job.at(got / pack.bytes * 0.99);
      yield chunk;
    }
    into.close();
    if (got < pack.bytes) {
      throw const SpeechPackException(SpeechPackProblem.offline);
    }
    if ('${hash.value}' != pack.sha256) {
      throw const SpeechPackException(SpeechPackProblem.damaged);
    }
  }
}

class _Job {
  final progress = StreamController<double>.broadcast();
  late final Future<void> finished;
  double done = 0;

  final _stop = Completer<void>();
  bool get isStopped => _stop.isCompleted;

  /// Also breaks the connection: one that says nothing would hold the job.
  Future<void> get stopped => _stop.future;
  void stop() => isStopped ? null : _stop.complete();

  /// [finished], whatever came of it.
  Future<void> get over => finished.then((_) {}, onError: (Object _) {});

  void at(double part) {
    done = part;
    progress.add(part);
  }
}

class _Hash implements Sink<Digest> {
  late final Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
