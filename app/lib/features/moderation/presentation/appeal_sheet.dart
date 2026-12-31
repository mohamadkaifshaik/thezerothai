import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../data/moderation_repository.dart';
import '../domain/community_rules.dart';
import '../domain/enforcement_copy.dart';
import 'appeal_error_messages.dart';
import 'bloc/appeal_cubit.dart';

/// Opens the appeal form for [enforcement]. Answers the enforcement as the
/// server returned it after a sent appeal, or null when nothing was sent.
Future<pb.Enforcement?> showAppealSheet(
  BuildContext context,
  pb.Enforcement enforcement,
) async {
  final cubit = AppealCubit(
    repository: context.read<ModerationRepository>(),
    enforcementId: enforcement.enforcementId,
  );
  try {
    await showAppSheet<void>(
      context: context,
      semanticLabel: 'Appeal',
      tabletDialogMaxWidth: AppSize.sheetDialog,
      // A drag closes a sheet without asking.
      enableDrag: false,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: AppealSheet(enforcement: enforcement),
      ),
    );
    return cubit.state.result;
  } finally {
    unawaited(cubit.close());
  }
}

/// The appeal form: the decision in view, what to say, one send. Closes
/// itself once sent.
class AppealSheet extends StatefulWidget {
  const AppealSheet({super.key, required this.enforcement});

  final pb.Enforcement enforcement;

  @override
  State<AppealSheet> createState() => _AppealSheetState();
}

class _AppealSheetState extends State<AppealSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Cancel, Back and a tap beside the form ask before they drop what was
  /// written. An appeal on its way is waited for: its answer is shown on the
  /// page below.
  Future<void> _askToLeave() async {
    if (context.read<AppealCubit>().state.submitting) return;
    final discard = await showAppDiscardConfirm(
      context,
      title: 'Discard your appeal?',
      message: 'What you wrote will not be saved.',
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AppealCubit>();
    return BlocConsumer<AppealCubit, AppealState>(
      listenWhen: (a, b) => !a.sent && b.sent,
      listener: (context, _) => Navigator.of(context).pop(),
      builder: (context, state) => PopScope(
        canPop: !state.submitting && state.text.trim().isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_askToLeave());
        },
        child: _form(cubit, state),
      ),
    );
  }

  Widget _form(AppealCubit cubit, AppealState state) => AppSheetForm(
    title: 'Appeal this decision',
    note:
        "A moderator who didn't make it will look again. You can appeal "
        'each decision once.',
    action: AppPillButton(
      key: const ValueKey('appeal-send'),
      label: 'Send appeal',
      size: AppButtonSize.large,
      busy: state.submitting,
      onPressed: state.canSubmit ? cubit.submit : null,
    ),
    children: [
      const SizedBox(height: AppSpacing.md),
      _InView(widget.enforcement),
      AppTextField(
        label: 'What did we get wrong?',
        controller: _text,
        enabled: !state.submitting,
        onChanged: cubit.textChanged,
        minLines: 5,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        limit: kMaxAppealCodePoints,
        remaining: state.remaining,
        error: state.error == null ? null : appealErrorMessage(state.error!),
        gapAbove: AppSpacing.md,
      ),
    ],
  );
}

/// The decision being appealed.
class _InView extends StatelessWidget {
  const _InView(this.enforcement);

  final pb.Enforcement enforcement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = enforcement;
    final end = enforcementEnd(e);
    final line = [
      if (e.ruleCode.isNotEmpty) 'Rule: ${ruleCodeLabel(e.ruleCode)}.',
      if (e.active && end != null) 'Until ${formatDay(end)}',
      if (e.active && end == null) 'Until it is lifted',
    ].join(' ');
    return AppSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(enforcementHeadline(e), style: theme.textTheme.titleSmall),
          if (line.isNotEmpty)
            Text(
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
