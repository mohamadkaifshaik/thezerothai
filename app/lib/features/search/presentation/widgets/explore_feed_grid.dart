import 'package:material_ui/material_ui.dart';

import '../bloc/explore_feed_cubit.dart';

/// The Explore tab's grid of the composed feed, as a sliver.
///
/// A placeholder for now: it renders nothing until the grid lands.
class ExploreFeedBody extends StatelessWidget {
  const ExploreFeedBody({
    super.key,
    required this.cubit,
    required this.onOpenEntry,
  });

  /// The feed, owned by the Explore screen (started when the tab is shown).
  final ExploreFeedCubit cubit;

  /// Opens the entry at this index of the feed's entries.
  final void Function(int index) onOpenEntry;

  @override
  Widget build(BuildContext context) =>
      const SliverToBoxAdapter(child: SizedBox.shrink());
}
