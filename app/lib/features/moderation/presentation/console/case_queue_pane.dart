import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_widgets.dart';

/// The case queue: state tabs, type and severity filters, the server's order
/// (priority, then oldest), and "Load more" for the next page.
class CaseQueuePane extends StatelessWidget {
  const CaseQueuePane({
    super.key,
    required this.selectedCaseId,
    required this.onOpen,
    required this.now,
  });

  final String? selectedCaseId;
  final ValueChanged<pb.ModerationCase> onOpen;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CaseQueueCubit>();
    return BlocBuilder<CaseQueueCubit, CaseQueueState>(
      builder: (context, state) {
        final f = state.filter;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  for (final s in kCaseStates)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpacing.sm,
                      ),
                      child: ChoiceChip(
                        key: ValueKey('case-state-${s.value}'),
                        label: Text(caseStateLabel(s)),
                        selected: f.state == s,
                        onSelected: (_) => cubit.load(f.copyWith(state: s)),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  _FilterMenu<pb.ReportTargetType>(
                    key: const ValueKey('case-filter-type'),
                    label: 'Type',
                    value: f.targetType,
                    values: kCaseTargetTypes,
                    labelOf: targetTypeLabel,
                    onChanged: (t) =>
                        cubit.load(f.copyWith(targetType: () => t)),
                  ),
                  _FilterMenu<pb.CaseSeverity>(
                    key: const ValueKey('case-filter-severity'),
                    label: 'Severity',
                    value: f.severity,
                    values: kCaseSeverities,
                    labelOf: severityLabel,
                    onChanged: (s) => cubit.load(f.copyWith(severity: () => s)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(child: _list(context, cubit, state)),
          ],
        );
      },
    );
  }

  Widget _list(BuildContext context, CaseQueueCubit cubit, CaseQueueState s) {
    if (s.loading) return const AppLoadingView(label: 'Loading cases');
    if (s.error != null && s.items.isEmpty) {
      return AppErrorView(error: s.error!, onRetry: cubit.load);
    }
    if (s.items.isEmpty) {
      return const AppStateView(
        icon: Icons.inbox_outlined,
        title: 'No cases here.',
      );
    }
    return RefreshIndicator(
      onRefresh: cubit.load,
      child: ListView.builder(
        itemCount: s.items.length + 1,
        itemBuilder: (context, i) {
          if (i == s.items.length) {
            return ConsoleListFooter(
              hasMore: s.hasMore,
              loadingMore: s.loadingMore,
              error: s.error,
              onMore: cubit.loadMore,
            );
          }
          final c = s.items[i];
          return CaseTile(
            key: ValueKey('case-${c.caseId}'),
            moderationCase: c,
            selected: c.caseId == selectedCaseId,
            now: now(),
            onTap: () => onOpen(c),
          );
        },
      ),
    );
  }
}

/// A filter as a menu chip: "Type: Any" until one is picked.
class _FilterMenu<T> extends StatelessWidget {
  const _FilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.values,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<T> values;
  final String Function(T) labelOf;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          onPressed: () => onChanged(null),
          child: const Text('Any'),
        ),
        for (final option in values)
          MenuItemButton(
            onPressed: () => onChanged(option),
            child: Text(labelOf(option)),
          ),
      ],
      builder: (context, controller, _) => InputChip(
        label: Text('$label: ${v == null ? 'Any' : labelOf(v)}'),
        selected: v != null,
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        deleteIcon: v == null ? null : const Icon(Icons.close, size: 18),
        onDeleted: v == null ? null : () => onChanged(null),
      ),
    );
  }
}

/// One queue row: severity, type, reasons, reporters and age.
class CaseTile extends StatelessWidget {
  const CaseTile({
    super.key,
    required this.moderationCase,
    required this.selected,
    required this.now,
    required this.onTap,
  });

  final pb.ModerationCase moderationCase;
  final bool selected;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = moderationCase;
    final reasons = [...c.reasons]..sort((a, b) => b.count.compareTo(a.count));
    final reasonText = reasons
        .take(3)
        .map((r) => '${reasonShortLabel(r.reason)} ${r.count}')
        .join(' · ');
    final last = c.hasLastReportedAt()
        ? formatRelativeTime(c.lastReportedAt.toDateTime(), now)
        : '';
    return ListTile(
      selected: selected,
      selectedTileColor: context.appColors.selectedRow,
      onTap: onTap,
      minVerticalPadding: AppSpacing.sm,
      title: Row(
        children: [
          SeverityBadge(severity: c.severity),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              targetTypeLabel(c.targetType),
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (c.preservationHold)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: AppSpacing.xs),
              child: Icon(Icons.lock_clock_outlined, size: AppIconSize.md),
            ),
          if (c.linkFlags.isNotEmpty)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: AppSpacing.xs),
              child: Icon(Icons.link_off, size: AppIconSize.md),
            ),
        ],
      ),
      subtitle: Text(
        [
          if (reasonText.isNotEmpty) reasonText,
          '${c.reporterCount} reporter${c.reporterCount == 1 ? '' : 's'}',
          if (last.isNotEmpty) last,
        ].join('\n'),
      ),
      isThreeLine: reasonText.isNotEmpty,
    );
  }
}
