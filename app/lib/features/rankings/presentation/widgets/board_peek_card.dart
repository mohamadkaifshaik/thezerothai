import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../domain/ranking_models.dart';
import '../bloc/rankings_cubit.dart';
import '../bloc/rankings_state.dart';
import 'rank_row.dart';

/// Beside someone's place: the board it was opened from, around them. Nothing
/// when that board does not have them.
class BoardPeekCard extends StatelessWidget {
  const BoardPeekCard({super.key, required this.handle});

  final String handle;

  static const _rows = 4;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RankingsCubit, RankingsState>(
      builder: (context, state) {
        final entries = state.data?.entries ?? const <LeaderboardEntry>[];
        final at = entries.indexWhere((e) => e.handle == handle);
        if (at < 0) return const SizedBox.shrink();
        final from = (at - 1).clamp(0, (entries.length - _rows).clamp(0, 99));
        return ContextPaneCard(
          title: 'On the board',
          actionLabel: 'Full board',
          onAction: () => context.canPop()
              ? context.pop()
              : context.go(AppRouter.rankingsPath),
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              children: [
                for (final e in entries.skip(from).take(_rows))
                  RankRow(
                    key: ValueKey(e.userId),
                    entry: e,
                    tied: isTiedIn(entries, e),
                    marked: e.handle == handle,
                    onTap: e.handle == handle
                        ? () {}
                        : () => context.pushReplacement(
                            AppRouter.creatorRankPath(
                              e.handle,
                              window: state.window.name,
                            ),
                          ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
