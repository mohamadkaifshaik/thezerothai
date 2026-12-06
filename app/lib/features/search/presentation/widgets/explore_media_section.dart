import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/explore_media.dart';
import '../bloc/explore_media_cubit.dart';
import '../bloc/trends_cubit.dart';
import '../bloc/trends_state.dart';

/// Opens a tile's photo viewer (the route index is 1-based).
void openExploreMediaTile(BuildContext context, ExploreMediaTile tile) =>
    context.push(AppRouter.postPhotoPath(tile.postId, tile.index + 1));

/// Starts [cubit] with the top trends once the shared list has rows, and
/// never again ([ExploreMediaCubit.start] latches), so a refreshed list or a
/// rebuild asks nothing. Needs [TrendsCubit] in scope.
class ExploreMediaStarter extends StatefulWidget {
  const ExploreMediaStarter({
    super.key,
    required this.cubit,
    required this.child,
  });

  final ExploreMediaCubit cubit;
  final Widget child;

  @override
  State<ExploreMediaStarter> createState() => _ExploreMediaStarterState();
}

class _ExploreMediaStarterState extends State<ExploreMediaStarter> {
  void _maybe(TrendsState state) {
    if (state.trends.isEmpty) return;
    widget.cubit.start([
      for (final t in state.trends.take(kExploreTopTrends)) t.tag,
    ]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybe(context.read<TrendsCubit>().state);
    });
  }

  @override
  Widget build(BuildContext context) => BlocListener<TrendsCubit, TrendsState>(
    listener: (_, state) => _maybe(state),
    child: widget.child,
  );
}

/// Tiles per row for a row [width] dp wide: about
/// [AppExplorePeopleLayout.mediaTileTarget] dp each, 3 to 6.
int exploreMediaColumns(double width) => math.max(
  AppExplorePeopleLayout.mediaMinColumns,
  math.min(
    AppExplorePeopleLayout.mediaMaxColumns,
    (width / AppExplorePeopleLayout.mediaTileTarget).floor(),
  ),
);
