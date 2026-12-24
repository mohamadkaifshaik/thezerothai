import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../communities_error_messages.dart';
import '../widgets/community_unavailable_view.dart';

/// The list of one tab of Manage: its rows a page at a time, with the same
/// loading, empty, refused and failed states on every tab.
class ManageList extends StatelessWidget {
  const ManageList({
    super.key,
    required this.loading,
    required this.loadingLabel,
    required this.error,
    required this.empty,
    required this.rows,
    required this.onLoad,
    required this.onMore,
    required this.hasMore,
    required this.loadingMore,
    required this.moreFailed,
    this.lead,
    this.tail,
  });

  final bool loading;
  final String loadingLabel;

  /// Why there are no rows at all.
  final AppException? error;

  /// Stands in for the rows when there are none.
  final AppEmptyView empty;
  final List<Widget> rows;
  final RefreshCallback onLoad;
  final VoidCallback onMore;
  final bool hasMore;
  final bool loadingMore;
  final bool moreFailed;

  /// Above and below the rows, with them only.
  final Widget? lead;
  final Widget? tail;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onLoad,
    child: ScrollPrefetchListener(
      enabled: hasMore && !loadingMore && !moreFailed,
      onPrefetch: onMore,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ..._slivers(context),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
          const ShellBottomInsetSliver(),
        ],
      ),
    ),
  );

  List<Widget> _slivers(BuildContext context) {
    // As tall as what is left, so that it can still be pulled to refresh.
    Widget centered(Widget child) => SliverLayoutBuilder(
      builder: (context, constraints) => SliverToBoxAdapter(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.remainingPaintExtent,
          ),
          child: Center(child: child),
        ),
      ),
    );
    if (loading) {
      return [
        SliverToBoxAdapter(
          child: UserListSkeleton(semanticsLabel: loadingLabel),
        ),
      ];
    }
    if (error case final error?) {
      return [
        centered(switch (error) {
          NotFoundException() => const CommunityUnavailableView(),
          CommunityForbiddenException() ||
          FeatureDisabledException() => AppEmptyView(
            icon: Icons.lock_outline,
            title: communitiesErrorMessage(error),
          ),
          _ => AppErrorView(error: error, onRetry: onLoad),
        }),
      ];
    }
    if (rows.isEmpty && !hasMore) return [centered(empty)];
    return [
      if (lead case final lead?) SliverToBoxAdapter(child: lead),
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (_, i) => rows[i],
      ),
      if (loadingMore)
        const SliverToBoxAdapter(child: AppLoadMoreFooter.loading())
      else if (moreFailed || (hasMore && rows.isEmpty))
        SliverToBoxAdapter(
          child: AppPillButton(
            label: moreFailed ? "Couldn't load more. Retry" : 'Load more',
            variant: AppButtonVariant.text,
            onPressed: onMore,
          ),
        ),
      if (tail case final tail?) SliverToBoxAdapter(child: tail),
    ];
  }
}

/// A muted line over or under the rows of a tab.
class ManageNote extends StatelessWidget {
  const ManageNote(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.smd,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// "Decline" and "Approve" under a request or a post, or one answer alone.
class ManageAnswers extends StatelessWidget {
  const ManageAnswers({
    super.key,
    required this.of,
    required this.busy,
    required this.onApprove,
    required this.onDecline,
  });

  /// Whose request or post, for the spoken labels ("post by Leela").
  final String of;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    children: [
      AppPillButton(
        label: 'Decline',
        semanticsLabel: 'Decline $of',
        compact: true,
        variant: AppButtonVariant.outline,
        onPressed: busy ? null : onDecline,
      ),
      AppPillButton(
        label: 'Approve',
        semanticsLabel: 'Approve $of',
        compact: true,
        variant: AppButtonVariant.navy,
        onPressed: busy ? null : onApprove,
      ),
    ],
  );
}

/// The heading of a part of a tab's list.
class ManageHeading extends StatelessWidget {
  const ManageHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.smd,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// What a tab narrows its list to: one chip each, in a row that scrolls.
class ManageChips<T> extends StatelessWidget {
  const ManageChips({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.sm,
      AppSpacing.md,
      0,
    ),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        for (final value in values)
          ChoiceChip(
            label: Text(label(value)),
            selected: value == selected,
            onSelected: (_) => onSelected(value),
          ),
      ],
    ),
  );
}
