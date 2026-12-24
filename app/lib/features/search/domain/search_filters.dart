import 'package:flutter/foundation.dart';

/// How far back the posts of a search go.
enum SearchWhen {
  any('Any time'),
  week('This week'),
  today('Today');

  const SearchWhen(this.label);

  final String label;

  /// The oldest time kept at [now]: the start of today, or of the day six
  /// days ago; null keeps everything.
  DateTime? since(DateTime now) => switch (this) {
    SearchWhen.any => null,
    SearchWhen.week => DateTime(now.year, now.month, now.day - 6),
    SearchWhen.today => DateTime(now.year, now.month, now.day),
  };
}

/// What the posts of a search are narrowed to: one choice for the page.
@immutable
class SearchFilters {
  const SearchFilters({this.fromFollowing = false, this.when = SearchWhen.any});

  /// Only people the viewer follows (`search_filters`).
  final bool fromFollowing;
  final SearchWhen when;

  SearchFilters copyWith({bool? fromFollowing, SearchWhen? when}) =>
      SearchFilters(
        fromFollowing: fromFollowing ?? this.fromFollowing,
        when: when ?? this.when,
      );

  @override
  bool operator ==(Object other) =>
      other is SearchFilters &&
      other.fromFollowing == fromFollowing &&
      other.when == when;

  @override
  int get hashCode => Object.hash(fromFollowing, when);
}
