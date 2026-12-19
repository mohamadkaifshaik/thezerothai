part of 'message_receiver.dart';

/// The class of an `internal` / `deadline` / `unavailable` answer, from the
/// error code and the receiver's own probes (§7.1).
enum _FailKind {
  /// `unavailable`, from the call or from a probe: the device is down.
  deviceDown,

  /// `internal`, the describe probe answered: message-specific.
  witnessed,

  /// `deadline`, the describe probe answered: a witnessed crash.
  witnessedCrash,

  /// `deadline`, the describe probe failed: an unwitnessed crash.
  unwitnessedCrash,

  /// `internal`, the describe probe failed, the device probe answered.
  groupLevel,

  /// `internal`, both probes failed: the device-level breaker.
  breaker,
}

typedef _Fail = ({_FailKind kind, int stamp});

/// Engine probes and retry admission only. The caller commits the result.
extension _DeferredRetry on MessageReceiver {
  /// §7.1: the class of the answer [code] on a message tried on
  /// [groupState], from the probes. P1 = `describe(groupState)` (read-only,
  /// its result dropped); P2 = `randomBytes(1)`, only when P1 failed with
  /// something other than `unavailable`. `stamp` is the success count
  /// before P2 (an unwitnessed crash is promoted once it has grown, so a
  /// device probe that answers counts as a later success).
  ///
  /// A ruling after the design (fix round 1; it amends §7.2's "`unavailable`
  /// from a probe is device-down"): a `deadline` whose probe answers
  /// `unavailable` is an UNWITNESSED CRASH, not a device-down answer that
  /// counts nothing. On the web the second crash of a run makes every later
  /// call `unavailable`; counted as `cu`, that message is promoted by the
  /// first engine success after the resume and is a row at its second
  /// crash, instead of reaching the engine a third time.
  Future<_Fail> _classify(MlsErrorCode code, Uint8List groupState) async {
    if (code == MlsErrorCode.unavailable) {
      return (kind: _FailKind.deviceDown, stamp: _okSeq);
    }
    final crash = code == MlsErrorCode.deadline;
    if (crash) _deadlineThisRun = true;
    if (await _probe1(groupState) case final p1?) {
      if (!p1) {
        return (
          kind: crash ? _FailKind.unwitnessedCrash : _FailKind.deviceDown,
          stamp: _okSeq,
        );
      }
      return (
        kind: crash ? _FailKind.witnessedCrash : _FailKind.witnessed,
        stamp: _okSeq,
      );
    }
    final stamp = _okSeq;
    // The receiver-wide hold's last wait, as it was before the device
    // probe (its success clears it, as any engine success does).
    final backoff = _engineHoldBackoff;
    bool? p2;
    try {
      await _counted(_engine().randomBytes(1));
      p2 = true;
    } on MlsException catch (e) {
      p2 = e.code == MlsErrorCode.unavailable ? null : false;
    } on Object catch (e, s) {
      // Not an engine answer: a failed probe all the same, and a bug is
      // reported by its step name.
      _reportIfBug(e, s, 'receive.probe.device');
      p2 = false;
    }
    if (crash) {
      // An unwitnessed crash sets the receiver-wide hold whatever the
      // device probe answered. That probe's own success must not start the
      // doubling again just before the hold is set (fix round 2): the
      // earlier wait is kept, so consecutive unwitnessed crashes still
      // double. The success itself stays counted (it promotes the item).
      if (p2 == true) _engineHoldBackoff = backoff;
      return (kind: _FailKind.unwitnessedCrash, stamp: stamp);
    }
    if (p2 == null) return (kind: _FailKind.deviceDown, stamp: stamp);
    return (kind: p2 ? _FailKind.groupLevel : _FailKind.breaker, stamp: stamp);
  }

  /// P1: true when `describe` answered, false when it answered
  /// `unavailable`, null when it failed any other way.
  Future<bool?> _probe1(Uint8List groupState) async {
    try {
      await _counted(_engine().describe(groupState));
      return true;
    } on MlsException catch (e) {
      return e.code == MlsErrorCode.unavailable ? false : null;
    } on Object catch (e, s) {
      // Not an engine answer: a failed probe all the same, and a bug is
      // reported by its step name.
      _reportIfBug(e, s, 'receive.probe.describe');
      return null;
    }
  }

  /// The freshness witness of an engine call on a DEFERRED message while
  /// no reconcile entry stands, asked inside the write body that would make
  /// the call, with [sync] read fresh there: [pass] is the RUNNING pass
  /// whose probe was answered for a request that sent the stored,
  /// non-empty since token, and the stored token is still that one (or the
  /// one that pass saved over it). The ONE check of a deferred retry
  /// ([_retryOne]) and of a final attempt with no reconcile entry
  /// ([_finalAttempts]). The sink's own pass, the public reconcile step, a
  /// detector probe's pass and anything after the pass ended never have it;
  /// a retirement clears it. Memory only
  /// ([ConversationContext.probeAnsweredIn]).
  bool _probeWitnessed(
    ConversationContext context,
    _Pass pass,
    ConversationSync sync,
  ) => context.probeAnsweredIn(pass, sync.sinceToken);

  /// A deferred item may be given to the engine now (§7.4): not attempted
  /// in this run, its last attempt at least [kDeferredRetrySpacing] away
  /// (either way: a local clock set back does not hold it for good), and
  /// for a crash-class item no crash-class retry and no `deadline` answer
  /// yet this run.
  bool _retryDue(DeferredItem item, int nowMicros) =>
      item.ru != _runId &&
      (nowMicros - item.la).abs() >= kDeferredRetrySpacing.inMicroseconds &&
      (!item.crashClass || (!_crashRetryUsed && !_deadlineThisRun));
}
