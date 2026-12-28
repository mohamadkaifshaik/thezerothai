import '../../../core/network/app_exception.dart';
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
/// teal, disputed is violet, a scam warning is red, and a story still
/// developing is amber.
enum StoryPillTone { verified, developing, disputed, scam }

StoryPillTone storyPillTone(StoryStatus status) => switch (status) {
  StoryStatus.STORY_STATUS_VERIFIED => StoryPillTone.verified,
  StoryStatus.STORY_STATUS_SCAM_WARNING => StoryPillTone.scam,
  StoryStatus.STORY_STATUS_DISPUTED => StoryPillTone.disputed,
  _ => StoryPillTone.developing,
};

/// The act label of a note still being rated: "PROPOSED · AFTER". Nothing
/// in the Pending Review tab reads as settled context.
String proposedLabel(String actLabel) => 'PROPOSED · $actLabel';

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

/// What a refused note, rating or report says ([StateConflictException] is
/// the server's `metadata["reason"]`: decide.go and source.go).
String storyErrorMessage(AppException error) => switch (error) {
  StateConflictException(:final reason) => switch (reason) {
    'account_too_new' => 'New accounts can take part after 7 days.',
    'story_mismatch' => 'This post already belongs to another story.',
    'post_kind' => 'Add context to the original post, not the repost.',
    'already_added' => 'You already added context to this part of the story.',
    'daily_limit' =>
      "You've reached today's limit for adding context. Try again tomorrow.",
    'story_full' => "This story can't take any more notes.",
    'own_node' => "You can't rate or report your own note.",
    'node_closed' => 'This note is closed.',
    'circular_source' => "The source can't be the same site the post links to.",
    'source_too_new' =>
      "This source's website is too new to be used as evidence.",
    'url_shortener' =>
      'Short links hide where they go. Paste the full link instead.',
    'source_redirects' =>
      "This link doesn't lead straight to a public page. Paste the page's "
          'own link.',
    'source_unreachable' =>
      "We couldn't open this link. Check it, or use another source.",
    'scam_source' =>
      "This link was flagged as a scam and can't be used as a source.",
    'link_not_allowed' =>
      "Only the post's author can add it to an existing story.",
    'story_locked' => "Context can't be added to a scam warning.",
    _ => "That can't be done right now. Please try again later.",
  },
  _ => error.message,
};

/// Maximum summary length, in characters (the server counts code points).
const kStorySummaryMax = 280;

/// Minimum summary length, in characters: enough to say something, far from an
/// essay.
const kStorySummaryMin = 15;

/// Whether [raw] says enough to be sent (counted as the server counts it).
bool storySummaryLongEnough(String raw) =>
    raw.trim().runes.length >= kStorySummaryMin;

/// Maximum title length, in characters.
const kStoryTitleMax = 160;

/// The client's half of the server's source rule: nothing at all, or an
/// absolute http(s) URL naming a website, no user name or password. The server re-checks it and
/// also refuses shorteners, redirect chains and very new sites.
String? sourceUrlError(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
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

/// Hosting platforms where anyone can publish under a subdomain (the
/// private section of the Public Suffix List, the common ones): the page's
/// owner is the subdomain, so "evil.github.io" names "evil.github.io", never
/// just "github.io".
const _sharedHostSuffixes = {
  'github.io',
  'gitlab.io',
  'blogspot.com',
  'wordpress.com',
  'wixsite.com',
  'weebly.com',
  'webflow.io',
  'square.site',
  'myshopify.com',
  'vercel.app',
  'netlify.app',
  'pages.dev',
  'workers.dev',
  'web.app',
  'firebaseapp.com',
  'appspot.com',
  'herokuapp.com',
  'onrender.com',
  'fly.dev',
  'glitch.me',
  'repl.co',
  'replit.app',
  'azurewebsites.net',
  'cloudfront.net',
  'ngrok.io',
  'ngrok-free.app',
  'trycloudflare.com',
  'carrd.co',
  'notion.site',
  'framer.website',
  'surge.sh',
  'neocities.org',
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
    } else if (labels.length >= 3 &&
        _sharedHostSuffixes.contains(
          labels.sublist(labels.length - 2).join('.'),
        )) {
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
