import 'dart:async';

import 'package:flutter/foundation.dart' show Listenable;

import 'speech_flow.dart';
import 'speech_segment.dart';

/// Somebody who speaks, a recording or a person at the microphone, as far as
/// the screen and the translation need it. It tells its listeners when more was
/// said, and when the text so far is over.
abstract interface class SpeechSource implements Listenable {
  /// Counts the texts. A segment of an older one (`SpeechSegment.id` begins
  /// with the count) is over, and nothing of it may show.
  int get take;

  /// The segments of this [take] so far.
  List<SpeechSegment> get said;

  /// What is said, as it is written down: first what is there already, then
  /// every segment that is new or has changed. Any number may listen; nobody
  /// has to.
  Stream<SpeechSegment> get segments;

  /// The whole text, once it is complete and can be kept. Null for one that
  /// never is.
  SpeechDone? get done;
}

/// What the sources share: they say all of their segments, and it tells what is
/// new.
class SegmentFeed {
  int get take => _take;
  int _take = 0;

  List<SpeechSegment> get said => _said;
  List<SpeechSegment> _said = const [];

  final _news = StreamController<SpeechSegment>.broadcast();

  late final Stream<SpeechSegment> segments = Stream.multi((out) {
    _said.forEach(out.add);
    final sub = _news.stream.listen(out.add, onDone: out.close);
    out.onCancel = sub.cancel;
  }, isBroadcast: true);

  /// [said] is the text of this [take] now.
  void tell(List<SpeechSegment> said) {
    if (_news.isClosed) return;
    final before = _said;
    _said = said;
    for (final (i, segment) in said.indexed) {
      if (i >= before.length || before[i] != segment) _news.add(segment);
    }
  }

  /// The text so far is over.
  void forget() {
    _take++;
    _said = const [];
  }

  void close() => unawaited(_news.close());
}
