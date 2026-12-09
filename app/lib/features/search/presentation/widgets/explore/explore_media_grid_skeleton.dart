import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';

/// Tiles of the loading placeholder grid.
const kExploreMediaSkeletonCount = 9;

/// How many columns the placeholder has in a column [width] wide in a window
/// [windowWidth] wide: a fixed [AppExplorePeopleLayout.mediaTabletColumns] on
/// a tablet (600-1199), else about [AppExplorePeopleLayout.mediaTileTarget] dp
/// per tile, 3 to 6 (3 on a phone and in a desktop pane).
int _skeletonColumns(double windowWidth, double width) =>
    windowWidth >= AppBreakpoints.mobile && windowWidth < AppBreakpoints.desktop
    ? AppExplorePeopleLayout.mediaTabletColumns
    : math.max(
        AppExplorePeopleLayout.mediaMinColumns,
        math.min(
          AppExplorePeopleLayout.mediaMaxColumns,
          (width / AppExplorePeopleLayout.mediaTileTarget).floor(),
        ),
      );

SliverGridDelegate _delegate(int columns) =>
    SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisSpacing: AppExplorePeopleLayout.mediaGap,
      crossAxisSpacing: AppExplorePeopleLayout.mediaGap,
      childAspectRatio: AppExplorePeopleLayout.mediaTileAspect,
    );

/// The placeholder of a media grid whose first page is on its way: a grid of
/// plain tiles under one label ("Loading photos"), static (no animation).
class ExploreMediaGridSkeleton extends StatelessWidget {
  const ExploreMediaGridSkeleton({
    super.key,
    this.count = kExploreMediaSkeletonCount,
    this.semanticsLabel = 'Loading photos',
  });

  final int count;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final windowWidth = MediaQuery.sizeOf(context).width;
    final color = Theme.of(context).colorScheme.surfaceContainerHigh;
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            0,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => GridView.builder(
              primary: false,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: _delegate(
                _skeletonColumns(windowWidth, constraints.maxWidth),
              ),
              itemCount: count,
              itemBuilder: (context, _) => ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: ColoredBox(color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
