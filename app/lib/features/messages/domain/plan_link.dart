/// A plan someone shared by its link: the plan's id, and the words around the
/// link ('' when the link was all).
typedef PlanLink = ({String beaconId, String words});

final _planLink = RegExp(
  r'https?://([^\s/?#]+)/plans/(\d{19})(?=$|[\s?#.,!)])\S*',
);

/// The first plan linked in [text] when the link is this app's own ([origin],
/// or the public site); null without one. The link leaves the words only
/// where it opens or ends them: inside a sentence it stays.
PlanLink? planLinkIn(String text, {String? origin}) {
  final hosts = {
    'dzeroth.com',
    if (origin != null) Uri.parse(origin).authority,
  };
  for (final match in _planLink.allMatches(text)) {
    if (!hosts.contains(match[1])) continue;
    final before = text.substring(0, match.start).trim();
    final after = text.substring(match.end).trim();
    return (
      beaconId: match[2]!,
      words: before.isEmpty || after.isEmpty ? '$before$after' : text,
    );
  }
  return null;
}
