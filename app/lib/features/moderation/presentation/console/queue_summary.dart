import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_note.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_widgets.dart';

/// "6", or "25+" while the server has more pages.
String queueCount(PagedState<Object> s) =>
    '${s.items.length}${s.hasMore ? '+' : ''}';

/// Beside the queue while no case is open: how much waits, and the next case
/// to take.
class QueueSummary extends StatelessWidget {
  const QueueSummary({super.key, required this.now, required this.onClaim});

  final DateTime Function() now;
  final ValueChanged<pb.ModerationCase> onClaim;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cases = context.watch<CaseQueueCubit>().state;
    final appeals = context.watch<AppealQueueCubit>().state;
    final open = cases.filter.state == pb.CaseState.CASE_STATE_PENDING;
    final urgent = cases.items
        .where(
          (c) =>
              c.severity == pb.CaseSeverity.CASE_SEVERITY_URGENT ||
              c.severity == pb.CaseSeverity.CASE_SEVERITY_HIGH,
        )
        .length;
    // The first nobody reviews: the server puts the most pressing on top.
    final next = open
        ? cases.items
              .where((c) => c.state == pb.CaseState.CASE_STATE_PENDING)
              .firstOrNull
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppBackHeader(title: 'Your queue', showBack: false, onBack: null),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 20,
            ),
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    for (final (count, label, pressing) in [
                      (
                        cases.loading ? '' : queueCount(cases),
                        '${caseStateLabel(cases.filter.state).toLowerCase()} '
                            'cases',
                        false,
                      ),
                      (
                        cases.loading ? '' : '$urgent',
                        'high severity',
                        urgent > 0,
                      ),
                      (
                        appeals.loading ? '' : queueCount(appeals),
                        'appeals waiting',
                        false,
                      ),
                    ])
                      Expanded(child: _Count(count, label, pressing: pressing)),
                  ],
                ),
              ),
              if (next != null) ...[
                const SizedBox(height: 18),
                AppSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ConsoleTitle('Next up'),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${caseTitle(next)}, '
                                  '${targetTypeLabel(next.targetType).toLowerCase()}',
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  [
                                    caseReports(next),
                                    if (caseAge(next, now()) case final age
                                        when age.isNotEmpty)
                                      age,
                                  ].join(', '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppPillButton(
                            key: const ValueKey('next-claim'),
                            label: 'Claim',
                            onPressed: () => onClaim(next),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const AppNote(
                'Encrypted messages appear here only when someone in the chat '
                'reports one. The rest of the chat stays private.',
                icon: DzIcons.lock,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.count, this.label, {required this.pressing});

  /// Empty while it loads.
  final String count;
  final String label;

  /// Some of them should not wait: said by the number's colour and by its
  /// own words.
  final bool pressing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: AppSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              count,
              style: theme.textTheme.displaySmall?.copyWith(
                fontSize: 34,
                height: 38 / 34,
                fontWeight: AppTypeTokens.weightDisplay,
                color: pressing ? theme.colorScheme.error : null,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
