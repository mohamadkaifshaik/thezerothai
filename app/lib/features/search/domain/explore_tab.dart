/// The top-level destinations in Explore.
enum ExploreTab {
  forYou('For you'),
  trending('Trending'),
  latest('Latest'),
  media('Media'),
  communities('Communities');

  const ExploreTab(this.label);

  final String label;
}

/// [selected] when it is still offered, else Trending (a flag turned off
/// while its tab was open).
ExploreTab resolveExploreTab(ExploreTab selected, List<ExploreTab> tabs) =>
    tabs.contains(selected) ? selected : ExploreTab.trending;
