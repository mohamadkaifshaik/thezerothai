import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../data/moderation_repository.dart';
import '../moderation_submission_intent.dart';
import '../../domain/enforcement_copy.dart';

@immutable
class AppealState {
  const AppealState({
    this.text = '',
    this.submitting = false,
    this.result,
    this.error,
  });

  final String text;
  final bool submitting;

  /// The enforcement as the server answered the appeal.
  final pb.Enforcement? result;
  final AppException? error;

  int get remaining => kMaxAppealCodePoints - text.trim().runes.length;
  bool get sent => result != null;
  bool get canSubmit =>
      !submitting && !sent && text.trim().isNotEmpty && remaining >= 0;
}

/// One appeal of one enforcement. One idempotency key per text, reused when
/// the same text is retried; editing the text starts a new key. Never
/// retries on its own.
class AppealCubit extends Cubit<AppealState> {
  AppealCubit({
    required ModerationRepository repository,
    required this.enforcementId,
    Uuid? uuid,
  }) : _repository = repository,
       _uuid = uuid ?? const Uuid(),
       super(const AppealState());

  final ModerationRepository _repository;
  final String enforcementId;
  final Uuid _uuid;
  final _intent = ModerationSubmissionIntent();

  void textChanged(String text) {
    if (state.submitting || state.sent) return;
    emit(AppealState(text: text));
  }

  Future<void> submit() async {
    if (!state.canSubmit) return;
    final key = _intent.keyFor(
      _uuid,
      targetId: enforcementId,
      text: state.text,
    );
    final text = state.text;
    emit(AppealState(text: text, submitting: true));
    try {
      final result = await _repository.submitAppeal(
        enforcementId: enforcementId,
        text: text.trim(),
        idempotencyKey: key,
      );
      if (isClosed) return;
      emit(AppealState(text: text, result: result));
    } on AppException catch (error) {
      if (isClosed) return;
      emit(AppealState(text: text, error: error));
    }
  }
}
