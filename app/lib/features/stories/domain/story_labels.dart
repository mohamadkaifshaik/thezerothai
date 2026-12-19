import '../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// The three acts' labels of a story's timeline: an EVENT reads
/// BEFORE / THIS CLIP (YOU ARE HERE) / AFTER, a CLAIM reads
/// ORIGINAL SOURCE / THIS POST / LATER CONTEXT. Nothing here says
/// "verified": the notes are rated by the community, not checked by
/// dzeroth.
class StoryActLabels {
  const StoryActLabels(this.before, this.here, this.after);

  final String before;
  final String here;
  final String after;

  static const event = StoryActLabels(
    'BEFORE',
    'THIS CLIP (YOU ARE HERE)',
    'AFTER',
  );
  static const claim = StoryActLabels(
    'ORIGINAL SOURCE',
    'THIS POST',
    'LATER CONTEXT',
  );

  static StoryActLabels of(StoryType type) =>
      type == StoryType.STORY_TYPE_CLAIM ? claim : event;

  String phase(StoryPhase phase) =>
      phase == StoryPhase.STORY_PHASE_AFTER ? after : before;
}

/// How a story's pill looks: an outcome added (the wire's VERIFIED) is
/// teal, a scam warning is red, everything else (developing, disputed) is
/// amber.
enum StoryPillTone { verified, developing, scam }

StoryPillTone storyPillTone(StoryStatus status) => switch (status) {
  StoryStatus.STORY_STATUS_VERIFIED => StoryPillTone.verified,
  StoryStatus.STORY_STATUS_SCAM_WARNING => StoryPillTone.scam,
  _ => StoryPillTone.developing,
};

/// The pill's words.
String storyPillLabel(pb.StorySummary s) => switch (s.status) {
  StoryStatus.STORY_STATUS_SCAM_WARNING =>
    '⚠ Scam / Fake Promo · Read Before Clicking',
  // The wire's VERIFIED means a community-rated AFTER note says how it
  // ended; it is never shown as a verification (no check mark either).
  StoryStatus.STORY_STATUS_VERIFIED => 'Full Story · Outcome added',
  StoryStatus.STORY_STATUS_DISPUTED => 'Full Story · Disputed',
  _ => 'Full Story · Developing',
};

/// The story still changes: sharing or reposting it first offers to read it.
bool storyStillDeveloping(pb.StorySummary s) =>
    s.status == StoryStatus.STORY_STATUS_DEVELOPING ||
    s.status == StoryStatus.STORY_STATUS_DISPUTED;

bool storyIsScam(pb.StorySummary s) =>
    s.status == StoryStatus.STORY_STATUS_SCAM_WARNING;

/// Maximum summary length, in characters (the server counts code points).
const kStorySummaryMax = 280;

/// Maximum title length, in characters.
const kStoryTitleMax = 160;

/// The client's half of the server's source rule: an absolute http(s) URL
/// naming a website, no user name or password. The server re-checks it and
/// also refuses shorteners, redirect chains and very new sites.
String? sourceUrlError(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return 'A source link is required.';
  if (s.length > 2048) return 'That link is too long.';
  final uri = Uri.tryParse(s);
  if (uri == null ||
      !uri.isAbsolute ||
      !(uri.scheme == 'https' || uri.scheme == 'http')) {
    return 'Paste a full link starting with https:// or http://';
  }
  if (uri.userInfo.isNotEmpty) {
    return 'The link must not contain a user name or password.';
  }
  if (!uri.host.contains('.')) return 'The link must name a public website.';
  return null;
}

/// The bare root domain shown on a source chip when the server sent none
/// (the server's `source_domain` is the registrable domain).
String sourceChipLabel(pb.StoryNode n) {
  if (n.sourceDomain.isNotEmpty) return n.sourceDomain;
  final host = Uri.tryParse(n.sourceUrl)?.host ?? '';
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// The sheet's heading: the story's title once an operator approved it (the
/// server sends none before), else a neutral "Full Story · N notes".
String storyHeading(pb.StorySummary s) {
  if (s.title.trim().isNotEmpty) return s.title;
  final n = s.publishedNodeCount;
  if (n <= 0) return 'Full Story';
  return 'Full Story · $n ${n == 1 ? 'note' : 'notes'}';
}

/// Second-level labels that are public suffixes under a country code
/// ("co.uk", "com.au"): the registrable domain takes one more label there.
/// A short list, not the full Public Suffix List: it covers the common
/// cases; the server's own source chip uses the full list.
const _multiPartSuffixes = {
  'co',
  'com',
  'org',
  'net',
  'gov',
  'ac',
  'edu',
  'or',
  'ne',
  'go',
  'gob',
  'nic',
  'mil',
  'ltd',
  'plc',
  'sch',
  'nom',
};

/// What a link's host reveals about who runs the page.
class LinkDestination {
  const LinkDestination({
    required this.host,
    required this.rootDomain,
    required this.lookalike,
  });

  /// [host] as a person reads it (percent-escapes decoded, lower case, no
  /// trailing dot).
  final String host;

  /// The registrable domain ("example.co.uk" for "a.b.example.co.uk").
  final String rootDomain;

  /// True when the host has non-ASCII letters (a possible look-alike).
  final bool lookalike;

  factory LinkDestination.of(String rawHost) {
    var host = rawHost.toLowerCase();
    try {
      host = Uri.decodeComponent(host);
    } on ArgumentError {
      // Keep the raw form.
    }
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    final labels = host.split('.');
    var take = 2;
    if (labels.length >= 3 &&
        labels.last.length == 2 &&
        _multiPartSuffixes.contains(labels[labels.length - 2])) {
      take = 3;
    }
    final root = labels.length <= take
        ? host
        : labels.sublist(labels.length - take).join('.');
    return LinkDestination(
      host: host,
      rootDomain: root,
      lookalike:
          host.runes.any((r) => r > 0x7f) ||
          host.startsWith('xn--') ||
          host.contains('.xn--'),
    );
  }
}
