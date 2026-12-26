import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;

/// The most rows `SearchCommunityMembers` answers (F36; the server clamps
/// `limit` to 1..20).
const kCommunityMemberSearchLimit = 20;

/// How long the members field waits after the last keystroke before it asks
/// (F36: 300 ms).
const kCommunityMemberSearchDebounce = Duration(milliseconds: 300);

/// The directory and "mine" are one response of at most this many rows at
/// Stage 0 (`ListCommunities`, `ListMyCommunities`). A list this long may be
/// cut short, so a filter over it cannot say that nothing matches (F37).
const kCommunitiesLoadedCap = 50;

/// What the members search field holds (F36).
enum MemberSearchInput {
  /// Nothing typed (or only "@"): the page shows its list.
  blank,

  /// One character: too short to ask; the page shows its list.
  tooShort,

  /// Something a handle can never start with (a space, a dot, a symbol):
  /// no call, a hint.
  invalid,

  /// Handle characters, but more than 15 of them (a handle is at most 15):
  /// no call, its own hint.
  tooLong,

  /// A prefix the server accepts.
  ready,
}

final _prefixChars = RegExp(r'^[A-Za-z0-9_]+$');

/// The handle prefix of [raw] as `SearchCommunityMembers` takes it: one
/// optional leading "@", then 2-15 characters of `[A-Za-z0-9_]`, lower-cased.
/// Null for anything else (nothing is sent then).
String? memberSearchPrefix(String raw) =>
    memberSearchInputOf(raw) == MemberSearchInput.ready
    ? _strip(raw).toLowerCase()
    : null;

/// How [raw] reads as a members search ([MemberSearchInput]).
MemberSearchInput memberSearchInputOf(String raw) {
  final text = _strip(raw);
  if (text.isEmpty) return MemberSearchInput.blank;
  if (!_prefixChars.hasMatch(text)) return MemberSearchInput.invalid;
  if (text.length > 15) return MemberSearchInput.tooLong;
  if (text.length < 2) return MemberSearchInput.tooShort;
  return MemberSearchInput.ready;
}

String _strip(String raw) {
  final text = raw.trim();
  return text.startsWith('@') ? text.substring(1) : text;
}

/// The communities of [list] whose name or description contains [query]
/// (case-insensitive, trimmed); all of them for a blank query. F37 v1: a
/// filter over the rows already loaded, no call.
List<pb.Community> filterCommunities(List<pb.Community> list, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return list;
  return [
    for (final c in list)
      if (c.name.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q))
        c,
  ];
}

/// A community's category as people read it; null for none
/// (UNSPECIFIED, or a value this build does not know).
String? communityCategoryLabel(pb.CommunityCategory category) =>
    switch (category) {
      pb.CommunityCategory.COMMUNITY_CATEGORY_SPORTS => 'Sports',
      pb.CommunityCategory.COMMUNITY_CATEGORY_TECH => 'Tech',
      pb.CommunityCategory.COMMUNITY_CATEGORY_FOOD => 'Food',
      pb.CommunityCategory.COMMUNITY_CATEGORY_ART => 'Art',
      pb.CommunityCategory.COMMUNITY_CATEGORY_MUSIC => 'Music',
      pb.CommunityCategory.COMMUNITY_CATEGORY_GAMING => 'Gaming',
      pb.CommunityCategory.COMMUNITY_CATEGORY_LEARNING => 'Learning',
      pb.CommunityCategory.COMMUNITY_CATEGORY_OTHER => 'Other',
      _ => null,
    };

/// The owner's choices on Create and Edit, in display order.
const kCommunityCategoryChoices = [
  pb.CommunityCategory.COMMUNITY_CATEGORY_ART,
  pb.CommunityCategory.COMMUNITY_CATEGORY_FOOD,
  pb.CommunityCategory.COMMUNITY_CATEGORY_SPORTS,
  pb.CommunityCategory.COMMUNITY_CATEGORY_TECH,
  pb.CommunityCategory.COMMUNITY_CATEGORY_MUSIC,
  pb.CommunityCategory.COMMUNITY_CATEGORY_GAMING,
  pb.CommunityCategory.COMMUNITY_CATEGORY_LEARNING,
  pb.CommunityCategory.COMMUNITY_CATEGORY_OTHER,
];

/// The directory's category filter: "For you" (every category) or one
/// server category (`ListCommunities.category`). "Other" is a pick, not a
/// filter.
enum CommunityTopic {
  forYou(pb.CommunityCategory.COMMUNITY_CATEGORY_UNSPECIFIED),
  sports(pb.CommunityCategory.COMMUNITY_CATEGORY_SPORTS),
  food(pb.CommunityCategory.COMMUNITY_CATEGORY_FOOD),
  art(pb.CommunityCategory.COMMUNITY_CATEGORY_ART),
  tech(pb.CommunityCategory.COMMUNITY_CATEGORY_TECH),
  music(pb.CommunityCategory.COMMUNITY_CATEGORY_MUSIC),
  gaming(pb.CommunityCategory.COMMUNITY_CATEGORY_GAMING),
  learning(pb.CommunityCategory.COMMUNITY_CATEGORY_LEARNING);

  const CommunityTopic(this.wire);

  /// UNSPECIFIED for [forYou]: every category.
  final pb.CommunityCategory wire;

  String get label => communityCategoryLabel(wire) ?? 'For you';

  /// Whether [community] belongs under this filter (every one under
  /// [forYou]). Used for rows the directory query did not filter (search).
  bool matches(pb.Community community) =>
      this == forYou || community.category == wire;

  /// The filter [community]'s category falls under; [forYou] for none or
  /// Other.
  static CommunityTopic of(pb.Community community) => values
      .skip(1)
      .firstWhere((t) => t.wire == community.category, orElse: () => forYou);
}

/// Whether a loaded list of [count] rows may be missing rows (a next page,
/// or the Stage 0 cap reached): then "nothing matches" is not a fact.
bool communitiesMayBeCut({required int count, required bool hasMore}) =>
    hasMore || count >= kCommunitiesLoadedCap;
