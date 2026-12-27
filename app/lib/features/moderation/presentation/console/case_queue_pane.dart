import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_menu_pill.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_widgets.dart';

/// The case queue: which cases, narrowed by severity and type, in the
/// server's order (priority, then oldest), and "Load more" for the next page.
/// Up, Down and Enter move through the cases.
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
            Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Filters',
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    AppMenuPill<pb.CaseState>(
                      key: const ValueKey('case-filter-state'),
                      label: caseStateLabel(f.state),
                      spoken: 'Cases: ${caseStateLabel(f.state)}',
                      selected: true,
                      items: (_) => [
                        for (final s in kCaseStates)
                          PopupMenuItem(
                            value: s,
                            child: AppFocusEdge(
                              outset: AppFocusEdge.aroundText,
                              child: Text(caseStateLabel(s)),
                            ),
                          ),
                      ],
                      onSelected: (s) => cubit.load(f.copyWith(state: s)),
                    ),
                    _narrow<pb.CaseSeverity>(
                      key: 'case-filter-severity',
                      label: 'Severity',
                      value: f.severity,
                      values: kCaseSeverities,
                      labelOf: severityLabel,
                      onChanged: (s) =>
                          cubit.load(f.copyWith(severity: () => s)),
                    ),
                    _narrow<pb.ReportTargetType>(
                      key: 'case-filter-type',
                      label: 'Type',
                      value: f.targetType,
                      values: kCaseTargetTypes,
                      labelOf: targetTypeLabel,
                      onChanged: (t) =>
                          cubit.load(f.copyWith(targetType: () => t)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Divider(height: 1, color: context.appColors.hairline),
            Expanded(child: _list(context, cubit, state)),
          ],
        );
      },
    );
  }

  /// A filter that starts at "any": its name until one is picked.
  Widget _narrow<T extends Object>({
    required String key,
    required String label,
    required T? value,
    required List<T> values,
    required String Function(T) labelOf,
    required ValueChanged<T?> onChanged,
  }) => AppMenuPill<(T?,)>(
    key: ValueKey(key),
    label: value == null ? label : labelOf(value),
    spoken: '$label: ${value == null ? 'any' : labelOf(value)}',
    selected: value != null,
    items: (_) => [
      const PopupMenuItem(
        value: (null,),
        child: AppFocusEdge(
          outset: AppFocusEdge.aroundText,
          child: Text('Any'),
        ),
      ),
      for (final option in values)
        PopupMenuItem(
          value: (option,),
          child: AppFocusEdge(
            outset: AppFocusEdge.aroundText,
            child: Text(labelOf(option)),
          ),
        ),
    ],
    onSelected: (picked) => onChanged(picked.$1),
  );

  Widget _list(BuildContext context, CaseQueueCubit cubit, CaseQueueState s) {
    if (s.loading) return const AppLoadingView(label: 'Loading cases');
    if (s.error != null && s.items.isEmpty) {
      return AppErrorView(error: s.error!, onRetry: cubit.load);
    }
    if (s.items.isEmpty) {
      return const AppStateView(icon: DzIcons.mail, title: 'No cases here.');
    }
    return RefreshIndicator(
      onRefresh: cubit.load,
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
          SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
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
      ),
    );
  }
}

/// One queue row: what it is about, what was reported and by how many, its
/// severity and its age.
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
    final colors = context.appColors;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final c = moderationCase;
    final title = caseTitle(c);
    final line = '${targetTypeLabel(c.targetType)}, ${caseReports(c)}';
    final age = caseAge(c, now);
    return Semantics(
      button: true,
      selected: selected,
      label: [
        title,
        line,
        '${severityLabel(c.severity)} severity',
        if (age.isNotEmpty) age,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? colors.tealTint : Colors.transparent,
        child: AppInkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.smd,
            ),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.hairline)),
            ),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      Text(line, style: muted),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: AppSpacing.xs,
                  children: [
                    SeverityBadge(severity: c.severity),
                    if (age.isNotEmpty) Text(age, style: muted),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
