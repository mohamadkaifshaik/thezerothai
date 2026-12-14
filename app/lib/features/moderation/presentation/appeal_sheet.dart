import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../data/moderation_repository.dart';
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
      material: const MaterialSheetOptions(
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
      ),
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: AppealSheet(kind: enforcement.kind),
      ),
    );
    return cubit.state.result;
  } finally {
    unawaited(cubit.close());
  }
}

/// The appeal form: what to say, one send. Closes itself once sent.
class AppealSheet extends StatelessWidget {
  const AppealSheet({super.key, required this.kind});

  final pb.EnforcementKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<AppealCubit>();
    return BlocListener<AppealCubit, AppealState>(
      listenWhen: (a, b) => !a.sent && b.sent,
      listener: (context, _) => Navigator.of(context).pop(),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.mobile),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: BlocBuilder<AppealCubit, AppealState>(
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Appeal: ${enforcementTitle(kind)}',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Tell us why you think this decision is wrong. A '
                    "moderator who didn't make it reviews your appeal. You "
                    'can appeal each decision once.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    key: const ValueKey('appeal-text'),
                    enabled: !state.submitting,
                    onChanged: cubit.textChanged,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: 'Your appeal',
                      counter: CharacterCounter(remaining: state.remaining),
                    ),
                  ),
                  if (state.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          appealErrorMessage(state.error!),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey('appeal-send'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, AppSpacing.minTapTarget),
                      ),
                      onPressed: state.canSubmit ? cubit.submit : null,
                      child: state.submitting
                          ? const SizedBox(
                              width: AppIconSize.md,
                              height: AppIconSize.md,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Send appeal'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
