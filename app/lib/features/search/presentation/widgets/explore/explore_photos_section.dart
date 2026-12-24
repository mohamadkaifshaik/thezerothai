import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../bloc/explore_feed_cubit.dart';
import '../../bloc/explore_feed_state.dart';
import 'explore_feed_preview.dart';
import 'explore_feed_tile.dart';
import 'explore_phone_type.dart';

const kExplorePhotosTitle = 'Photos people posted';

/// The last section of For you, as a sliver: the first photos and videos of
/// the feed, the first of them four times the size, in whole rows. "See all"
/// opens the Photos tab. Nothing while there are none to show: the tab says
/// why.
class ExplorePhotosSection extends StatelessWidget {
  const ExplorePhotosSection({
    super.key,
    required this.cubit,
    required this.onOpenEntry,
    required this.onSeeAll,
    this.autoplaySeed = 0,
  });

  final ExploreFeedCubit cubit;

  /// Opens the entry at this index of the feed's entries.
  final void Function(int index) onOpenEntry;
  final VoidCallback onSeeAll;

  /// See `ExploreFeedBody.autoplaySeed`.
  final int autoplaySeed;

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ExploreFeedCubit, ExploreFeedState>(
      bloc: cubit,
      builder: (context, state) {
        // A picture behind a warning has its place in the tab.
        final shown = [
          for (final (i, entry) in state.entries.indexed)
            if (!exploreEntryIsSensitive(entry)) (i, entry),
        ];
        if (shown.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }
        return SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExplorePhoneHeading(kExplorePhotosTitle, onSeeAll: onSeeAll),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: LayoutBuilder(
                  builder: (context, box) =>
                      _mosaic(context, box.maxWidth, shown),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _mosaic(
    BuildContext context,
    double width,
    List<(int, ExploreFeedEntry)> shown,
  ) {
    final w = (width - 2 * _gap) / 3;
    final h = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? w
        : w * 3 / 4;
    Widget tile((int, ExploreFeedEntry) item, {double times = 1}) {
      final (index, entry) = item;
      return SizedBox(
        key: ValueKey('explore-photo-${entry.tile.postId}'),
        width: w * times + _gap * (times - 1),
        height: h * times + _gap * (times - 1),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.postMediaTile),
          child: ExploreFeedTile(
            entry: entry,
            autoplaySeed: autoplaySeed,
            onOpen: () => onOpenEntry(index),
            onLongPress: () => unawaited(
              showExploreFeedPreview(context, entry: entry, cubit: cubit),
            ),
          ),
        ),
      );
    }

    if (shown.length < 3) {
      return Row(spacing: _gap, children: [for (final s in shown) tile(s)]);
    }
    return Column(
      spacing: _gap,
      children: [
        Row(
          spacing: _gap,
          children: [
            tile(shown[0], times: 2),
            Column(spacing: _gap, children: [tile(shown[1]), tile(shown[2])]),
          ],
        ),
        for (var i = 3; i + 3 <= shown.length && i < 9; i += 3)
          Row(
            spacing: _gap,
            children: [for (final s in shown.sublist(i, i + 3)) tile(s)],
          ),
      ],
    );
  }
}
