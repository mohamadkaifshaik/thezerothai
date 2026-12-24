import 'search_query.dart';

/// The tabs of the results screen `/search`, in display order.
enum SearchResultsTab {
  top('Top'),
  plans('Plans'),
  people('People'),

  /// Posts, newest first.
  latest('Posts'),

  /// The posts with photos or videos: a filter of [latest], not a tab of its
  /// own on the bar.
  media('Posts'),

  /// Communities by name prefix (`search_lists` and `communities`).
  communities('Communities'),

  /// Lists by name prefix (`search_lists` and `lists`).
  lists('Lists');

  const SearchResultsTab(this.label);

  final String label;

  /// The tab of the bar this belongs to.
  SearchResultsTab get onBar => this == media ? latest : this;

  /// The `tab=` value of the URL.
  String get queryValue => name;

  /// The tab a `/search?tab=<value>` link names, or the default for [query]
  /// when the value is missing or unknown: People for an `@handle` query,
  /// Top otherwise.
  static SearchResultsTab fromQuery(String? value, {String query = ''}) {
    for (final tab in values) {
      if (tab.name == value) return tab;
    }
    return SearchQuery.parse(query).kind == SearchQueryKind.handle
        ? people
        : top;
  }
}
