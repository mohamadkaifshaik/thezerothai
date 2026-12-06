/// The top-level destinations in Explore.
enum ExploreTab {
  forYou('For you'),
  explore('Explore');

  const ExploreTab(this.label);

  final String label;
}

/// The tab a link's `?tab=` names: `for-you` or `explore`; anything else
/// (including `nearby`, which opens the full Nearby list) is null.
ExploreTab? exploreTabOfLink(String? value) => switch (value) {
  'for-you' => ExploreTab.forYou,
  'explore' => ExploreTab.explore,
  _ => null,
};

/// [selected] when it is still offered, else Explore.
ExploreTab resolveExploreTab(ExploreTab selected, List<ExploreTab> tabs) =>
    tabs.contains(selected) ? selected : ExploreTab.explore;
