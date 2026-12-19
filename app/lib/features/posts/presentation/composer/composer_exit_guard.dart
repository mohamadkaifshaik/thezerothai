part of 'composer_screen.dart';

/// Decisions for one immutable composer state. No live cubit reads while
/// a dialog is open or while the route decides whether Back is allowed.
@immutable
class _ComposerSnapshot {
  _ComposerSnapshot(ComposerCubit cubit)
    : state = cubit.state,
      leaveAction = cubit.leaveAction,
      canSchedule = cubit.canSchedule;

  final ComposerState state;
  final LeaveAction leaveAction;
  final bool canSchedule;

  bool get scheduling => state.isScheduling && canSchedule;
  bool get canSubmit => state.canSubmit && !state.isSubmitting;
  bool get canLeaveFreely =>
      state.status == ComposerStatus.posted ||
      state.status == ComposerStatus.handedOff ||
      state.sessionEnded ||
      (!state.isSubmitting && leaveAction == LeaveAction.none);

  String? mediaNote(bool gif) => !state.hasAttachments
      ? null
      : gif
      ? kDraftsGifNote
      : kDraftsPhotosNote;
}
