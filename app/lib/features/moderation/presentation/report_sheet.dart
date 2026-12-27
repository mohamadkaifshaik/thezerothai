import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart'
    show ReportedMessageEdit;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../data/moderation_repository.dart';
import '../domain/report_rules.dart';
import 'bloc/report_cubit.dart';
import 'report_error_messages.dart';

/// How the report sheet was closed.
enum ReportOutcome {
  /// Dismissed, or the report was not sent.
  cancelled,

  /// The server accepted a new report.
  sent,

  /// The server already had this reporter's report for the target (a free
  /// no-op): nothing new was sent, and the sheet said so.
  alreadyReported,

  /// Sent, and the user asked to block the account next.
  blockRequested,
}

/// Opens the report sheet for one post or account.
///
/// [subject] names the target to a screen reader ("Report @alice's post"). [offerBlock] adds a "Block" action after a successful report;
/// the caller runs its own block flow when the result is
/// [ReportOutcome.blockRequested] (reusing `RelationshipCubit` and the block
/// confirmation, never a second implementation). [detail] is one extra
/// sentence under the title (what the reviewers will see), or null.
Future<ReportOutcome> showReportSheet(
  BuildContext context, {
  required ReportTargetType targetType,
  required String targetId,
  required String subject,
  String? blockLabel,
  String? detail,
  String? notFoundMessage,
  Uint8List? messagePayload,
  List<ReportedMessageEdit> messageEdits = const [],
}) async {
  final repository = context.read<ModerationRepository>();
  final onError = context.read<UnexpectedErrorReporter>();
  final cubit = ReportCubit(
    repository: repository,
    targetType: targetType,
    targetId: targetId,
    messagePayload: messagePayload,
    messageEdits: messageEdits,
    onUnexpectedError: onError,
  );
  try {
    // A dialog on the tablet layout (600-1199 dp), the sheet elsewhere.
    final result = await showAppSheet<ReportOutcome>(
      context: context,
      semanticLabel: 'Report $subject',
      tabletDialogMaxWidth: AppSize.sheetDialog,
      builder: (sheetContext) => BlocProvider.value(
        value: cubit,
        child: ReportSheet(
          blockLabel: blockLabel,
          detail: detail,
          notFoundMessage: notFoundMessage,
          otherReasonNote:
              targetType == ReportTargetType.REPORT_TARGET_TYPE_POST
              ? kReportOtherPostNote
              : null,
        ),
      ),
    );
    if (result != null) return result;
    // Swiped away or tapped outside after the report went through: it was
    // still sent, so the caller can say so.
    if (!cubit.state.sent) return ReportOutcome.cancelled;
    return cubit.state.alreadyReported
        ? ReportOutcome.alreadyReported
        : ReportOutcome.sent;
  } finally {
    unawaited(cubit.close());
  }
}

/// The content of the report sheet: reasons, optional note, send, and the
/// confirmation (with the optional follow-up "Block"). Drives a
/// [ReportCubit] provided above it.
class ReportSheet extends StatelessWidget {
  const ReportSheet({
    super.key,
    this.blockLabel,
    this.detail,
    this.otherReasonNote,
    this.notFoundMessage,
  });

  /// The NOT_FOUND text when it should name the target, or null for the
  /// generic one.
  final String? notFoundMessage;

  /// Shown under "Something else" while it is selected, or null.
  final String? otherReasonNote;

  /// One more sentence under the title (what a reported message shares).
  final String? detail;

  /// Label of the block follow-up ("Block @alice"); null hides it.
  final String? blockLabel;

  @override
  Widget build(BuildContext context) => BlocBuilder<ReportCubit, ReportState>(
    buildWhen: (a, b) => a.sent != b.sent,
    builder: (context, state) => state.sent
        ? _Confirmation(blockLabel: blockLabel)
        : _Form(
            detail: detail,
            otherReasonNote: otherReasonNote,
            notFoundMessage: notFoundMessage,
          ),
  );
}

class _Form extends StatefulWidget {
  const _Form({this.detail, this.otherReasonNote, this.notFoundMessage});

  final String? notFoundMessage;
  final String? otherReasonNote;
  final String? detail;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  /// The count shows from this many characters left.
  static const _countFrom = 100;

  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ReportCubit>();
    return BlocBuilder<ReportCubit, ReportState>(
      builder: (context, state) {
        final other = state.reason == ReportReason.REPORT_REASON_OTHER;
        final more = other || kOtherReportReasons.contains(state.reason);
        _ReasonRow row(ReportReason reason, {bool under = false}) => _ReasonRow(
          key: ValueKey('report-reason-${reason.value}'),
          label: reportReasonLabel(reason),
          under: under,
          selected: under || reason != ReportReason.REPORT_REASON_OTHER
              ? state.reason == reason
              : more,
          onTap: state.submitting ? null : () => cubit.selectReason(reason),
        );
        return AppSheetForm(
          title: 'Why are you reporting this?',
          note:
              'Reports are private. We review them within 48 hours.'
              '${widget.detail == null ? '' : ' ${widget.detail}'}',
          action: AppPillButton(
            label: 'Send report',
            size: AppButtonSize.large,
            busy: state.submitting,
            onPressed: state.canSubmit ? cubit.submit : null,
          ),
          children: [
            const SizedBox(height: AppSpacing.sm),
            for (final reason in kReportReasons) row(reason),
            if (more) ...[
              for (final reason in kOtherReportReasons)
                row(reason, under: true),
              if (other && widget.otherReasonNote != null)
                Padding(
                  key: const ValueKey('report-other-note'),
                  padding: const EdgeInsets.only(top: AppSpacing.smd),
                  child: AppNote(widget.otherReasonNote!),
                ),
            ],
            AppTextField(
              label: 'Add details',
              hint: 'Optional',
              controller: _note,
              enabled: !state.submitting,
              onChanged: cubit.noteChanged,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              limit: state.noteRemaining <= _countFrom
                  ? kMaxReportNoteCodePoints
                  : null,
              remaining: state.noteRemaining,
              gapAbove: AppSpacing.md,
            ),
            if (state.error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    reportErrorMessage(
                      error,
                      notFoundMessage: widget.notFoundMessage,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One reason: its label and a ring at the end. [under] is one of those
/// "Something else" brings up.
class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.under = false,
  });

  final String label;
  final bool selected;
  final bool under;

  /// Null: disabled.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        focusOutset: AppFocusEdge.aroundText,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: EdgeInsetsDirectional.fromSTEB(
            under ? 20 : AppSpacing.xs,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: context.appColors.hairline),
            ),
          ),
          child: Row(
            spacing: 14,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: AppFontSize.row,
                    fontWeight: selected
                        ? AppTypeTokens.weightUi
                        : AppTypeTokens.weightMedium,
                  ),
                ),
              ),
              SettingsRing(chosen: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _Confirmation extends StatelessWidget {
  const _Confirmation({required this.blockLabel});

  final String? blockLabel;

  @override
  Widget build(BuildContext context) {
    final already = context.select((ReportCubit c) => c.state.alreadyReported);
    return Semantics(
      liveRegion: true,
      explicitChildNodes: true,
      child: AppSheetForm(
        title: already
            ? "You've already reported this"
            : 'Thanks for reporting',
        note: already
            ? "We have your report and we'll look at it."
            : "We'll review it within 48 hours. Clearly illegal "
                  'content is removed as soon as we see it.',
        cancel: false,
        secondary: switch (blockLabel) {
          final label? => AppPillButton(
            label: label,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.large,
            onPressed: () =>
                Navigator.of(context).pop(ReportOutcome.blockRequested),
          ),
          null => null,
        },
        action: AppPillButton(
          label: 'Done',
          size: AppButtonSize.large,
          onPressed: () => Navigator.of(
            context,
          ).pop(already ? ReportOutcome.alreadyReported : ReportOutcome.sent),
        ),
      ),
    );
  }
}
