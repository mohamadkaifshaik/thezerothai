/// The top-level destinations in Explore.
enum ExploreTab {
  forYou('For you'),

  /// Plans in and around the viewer's area; offered with `beacons` and
  /// `location` on.
  nearby('Nearby'),
  photos('Photos');

  const ExploreTab(this.label);

  final String label;
}

/// The tab a link's `?tab=` names; null for anything else. `explore` is what
/// links called the photos before the tab had their name.
ExploreTab? exploreTabOfLink(String? value) => switch (value) {
  'for-you' => ExploreTab.forYou,
  'nearby' => ExploreTab.nearby,
  'photos' || 'explore' => ExploreTab.photos,
  _ => null,
};

/// [selected] when it is still offered, else For you.
ExploreTab resolveExploreTab(ExploreTab selected, List<ExploreTab> tabs) =>
    tabs.contains(selected) ? selected : ExploreTab.forYou;
