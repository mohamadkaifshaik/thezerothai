import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../../domain/report_rules.dart';
import 'console_copy.dart';

/// The reports of a case one by one: the reason, what kind of account sent it
/// and their note. Who it was is an admin's to see.
Future<void> showCaseReportsSheet(
  BuildContext context,
  pb.GetCaseResponse detail,
) {
  final c = detail.case_1;
  return _show(
    context,
    title: 'Reports',
    note:
        '${caseReports(c)}, weighted '
        '${c.weightedReporters.toStringAsFixed(1)} by account age.',
    rows: [
      for (final r in detail.reports)
        _Record(
          title: reportReasonLabel(r.reason),
          lines: [
            '${reporterAgeLabel(r.reporterAge)}${r.open ? '' : ', closed'}',
            if (r.note.isNotEmpty) '\u201C${r.note}\u201D',
            if (r.reporterId.isNotEmpty) 'Reporter ${r.reporterId}',
            if (r.hasCreatedAt()) formatScheduledTime(r.createdAt.toDateTime()),
          ],
        ),
    ],
  );
}

/// Every step the staff took on the case.
Future<void> showCaseAuditSheet(
  BuildContext context,
  pb.GetCaseResponse detail,
) => _show(
  context,
  title: 'Audit trail',
  note: detail.audit.isEmpty ? 'Nothing recorded yet.' : null,
  rows: [
    for (final a in detail.audit)
      _Record(
        title: a.action.replaceAll('_', ' ').toLowerCase(),
        lines: [
          staffRoleLabel(a.actorRole),
          if (a.priorState.isNotEmpty || a.newState.isNotEmpty)
            '${a.priorState} \u2192 ${a.newState}',
          if (a.reasonCode.isNotEmpty) a.reasonCode,
          if (a.note.isNotEmpty) '\u201C${a.note}\u201D',
          if (a.hasAt()) formatScheduledTime(a.at.toDateTime()),
        ],
      ),
  ],
);

Future<void> _show(
  BuildContext context, {
  required String title,
  required String? note,
  required List<Widget> rows,
}) => showAppSheet<void>(
  context: context,
  semanticLabel: title,
  tabletDialogMaxWidth: AppSize.sheetDialog,
  builder: (context) => AppSheetForm(
    title: title,
    note: note,
    cancel: false,
    action: AppPillButton(
      label: 'Close',
      variant: AppButtonVariant.outline,
      size: AppButtonSize.large,
      onPressed: () => Navigator.of(context).pop(),
    ),
    children: [
      const SizedBox(height: AppSpacing.md),
      ...rows,
    ],
  ),
);

class _Record extends StatelessWidget {
  const _Record({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          for (final line in lines)
            SelectableText(
              line,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
