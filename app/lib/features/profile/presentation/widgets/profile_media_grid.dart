import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../timeline/data/timeline_store.dart';
import 'profile_media_strip.dart';

/// The phone Media tab (design screen 6): every image of the profile's Media
/// feed in a square 3-column grid, 2 dp apart and around. Lazy (a sliver);
/// the feed view around it keeps the paging, the empty / error states and the
/// refresh, this only draws the rows differently.
class ProfileMediaGridSliver extends StatelessWidget {
  const ProfileMediaGridSliver({
    super.key,
    required this.entries,
    required this.onOpen,
  });

  final List<TimelineEntry> entries;

  /// Opens one image (the post's photo viewer).
  final void Function(ProfileMediaTile tile) onOpen;

  @override
  Widget build(BuildContext context) {
    final tiles = profileMediaTiles(entries, max: 1 << 30);
    return SliverPadding(
      padding: const EdgeInsets.all(AppProfilePhone.mediaGap),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: AppProfilePhone.mediaColumns,
          mainAxisSpacing: AppProfilePhone.mediaGap,
          crossAxisSpacing: AppProfilePhone.mediaGap,
        ),
        itemCount: tiles.length,
        itemBuilder: (context, i) => ProfileMediaThumb(
          key: ValueKey('profile-media-${tiles[i].postId}-${tiles[i].index}'),
          media: tiles[i].media,
          radius: 0,
          onOpen: () => onOpen(tiles[i]),
        ),
      ),
    );
  }
}
