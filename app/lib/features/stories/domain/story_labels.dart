import '../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// The three acts' labels of a story's timeline: an EVENT reads
/// BEFORE / THIS CLIP (YOU ARE HERE) / AFTER, a CLAIM reads
/// ORIGINAL SOURCE / THIS POST / VERIFIED CONTEXT.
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
    'VERIFIED CONTEXT',
  );

  static StoryActLabels of(StoryType type) =>
      type == StoryType.STORY_TYPE_CLAIM ? claim : event;

  String phase(StoryPhase phase) =>
      phase == StoryPhase.STORY_PHASE_AFTER ? after : before;
}

/// How a story's pill looks: verified is teal, a scam warning is red,
/// everything else (developing, disputed) is amber.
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
  StoryStatus.STORY_STATUS_VERIFIED => 'Full Story · Verified',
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
