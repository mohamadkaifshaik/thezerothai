import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/auth_failure.dart';

enum VerificationDelivery {
  idle,
  sending,
  accepted,
  failed,
  throttled,

  /// "I opened the link" was checked, and the email is not verified.
  unverified,
}

/// Scoped to the auth session so navigation cannot lose an in-flight send.
class VerificationDeliveryCubit extends Cubit<VerificationDelivery> {
  VerificationDeliveryCubit() : super(VerificationDelivery.idle);

  String? _uid;
  int _generation = 0;

  bool get sending => state == VerificationDelivery.sending;

  void reset() {
    _generation++;
    _uid = null;
    emit(VerificationDelivery.idle);
  }

  // The first auth event can arrive on either side of the signup result.
  void bind(String uid) {
    if (_uid != null && _uid != uid) reset();
    _uid = uid;
  }

  Future<void> signUp(
    Future<({String uid, bool accepted})?> Function() create,
  ) async {
    final generation = ++_generation;
    emit(VerificationDelivery.sending);
    try {
      final result = await create();
      if (isClosed || generation != _generation) return;
      if (result == null || (_uid != null && _uid != result.uid)) {
        reset();
        return;
      }
      _uid = result.uid;
      emit(
        result.accepted
            ? VerificationDelivery.accepted
            : VerificationDelivery.failed,
      );
    } catch (_) {
      if (!isClosed && generation == _generation) reset();
      rethrow;
    }
  }

  /// "I opened the link" found the email still unverified.
  void notVerified() {
    if (!isClosed && !sending) emit(VerificationDelivery.unverified);
  }

  Future<void> resend(Future<void> Function() send) async {
    if (sending) return;
    final generation = ++_generation;
    emit(VerificationDelivery.sending);
    VerificationDelivery outcome;
    try {
      await send();
      outcome = VerificationDelivery.accepted;
    } on AuthTooManyRequests {
      outcome = VerificationDelivery.throttled;
    } catch (_) {
      outcome = VerificationDelivery.failed;
    }
    if (!isClosed && generation == _generation) emit(outcome);
  }
}
