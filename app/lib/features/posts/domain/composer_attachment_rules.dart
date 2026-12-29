/// Name of the polls flag as exposed through `GetMeResponse.enabled_features`
/// (`FEATURE_POLLS`). The Poll button needs this and
/// `engagement`. A missing name means off. Never hardcode `'polls'` elsewhere.
const kFeaturePolls = 'polls';

/// Name of the GIF flag (`FEATURE_GIF`). The GIF button needs
/// this and `media`. A missing name means off. Never hardcode `'gif'`
/// elsewhere.
const kFeatureGif = 'gif';

/// Why a composer toolbar button is switched off. The tooltip is the reason
/// in words (a disabled button always says why).
enum ComposerBlock {
  /// The button is available.
  none,
  scheduled,
  hasPoll,
  hasVideo,
  hasGif,
  hasPhotos,

  /// A community is chosen as the audience: SchedulePost takes no
  /// `community_id`.
  inCommunity,

  /// A plan is attached (`CreatePost.beacon_id`): the server refuses it with
  /// a poll (VALIDATION `beacon_id`), and SchedulePost has no plan field.
  hasPlan;

  /// The tooltip of a button that this block disables.
  String get pollTooltip => switch (this) {
    hasVideo => "Polls can't have a video",
    hasPlan => "Polls can't go with a plan",
    scheduled => "Polls can't be scheduled",
    hasGif => "Polls can't have a GIF",
    hasPhotos => "Polls can't have photos",
    _ => 'Add poll',
  };

  String get planTooltip => switch (this) {
    hasPoll => "A plan can't go with a poll",
    scheduled => "A post with a plan can't be scheduled",
    _ => 'Add a plan',
  };

  String get gifTooltip => switch (this) {
    hasPoll => "Polls can't have a GIF",
    scheduled => "GIFs can't be scheduled",
    hasVideo => 'A video is attached',
    hasGif => 'One GIF per post',
    hasPhotos => "A GIF can't be added to photos",
    _ => 'Add a GIF',
  };

  String get photoTooltip => switch (this) {
    hasPoll => "Polls can't have photos",
    hasVideo => 'A video is attached',
    hasGif => "A GIF can't be added to photos",
    _ => 'Add photos',
  };

  String get videoTooltip => switch (this) {
    hasPoll => "Polls can't have a video",
    scheduled => "Videos can't be scheduled",
    _ => 'One video per post, without photos',
  };

  String get scheduleTooltip => switch (this) {
    hasPoll => "Polls can't be scheduled",
    hasVideo => "Videos can't be scheduled",
    hasGif => "GIFs can't be scheduled",
    inCommunity => "Community posts can't be scheduled",
    hasPlan => "A post with a plan can't be scheduled",
    _ => 'Schedule post',
  };
}

/// What the composer's bottom bar offers, in X's order (photo, GIF, poll,
/// schedule): one place decides it; widgets read the
/// answer and never restate a rule.
///
/// Inputs are facts about the draft: [hasPhotos], [hasGif] and [hasPoll] say
/// what is attached now, [scheduled] whether a time is set. [flagPolls] /
/// [flagGif] are the raw flags; the `engagement` and `media` prerequisites are
/// folded in by the caller as [engagementOn] / [mediaOn]. A reply or quote
/// composer never offers a poll ([isReply] / [isQuote]; a reply has no
/// composer screen today, the rule is here so the answer is never wrong).
class ComposerAttachmentRules {
  const ComposerAttachmentRules({
    required this.flagPolls,
    required this.engagementOn,
    required this.flagGif,
    required this.mediaOn,
    this.isReply = false,
    this.isQuote = false,
    this.hasPhotos = false,
    this.hasVideo = false,
    this.hasGif = false,
    this.hasPoll = false,
    this.scheduled = false,
    this.inCommunity = false,
    this.hasPlan = false,
    this.flagPlan = false,
  });

  final bool flagPolls;
  final bool engagementOn;
  final bool flagGif;
  final bool mediaOn;
  final bool isReply;
  final bool isQuote;
  final bool hasPhotos;
  final bool hasVideo;
  final bool hasGif;
  final bool hasPoll;
  final bool scheduled;

  /// A community is the chosen audience: it disables Schedule.
  final bool inCommunity;

  /// A plan is attached to the post.
  final bool hasPlan;

  /// Plans may be shared on posts (`beacons` and `post_beacon_embed`).
  final bool flagPlan;

  /// The Poll button exists at all.
  bool get showPoll => flagPolls && engagementOn && !isReply && !isQuote;

  /// The Plan button exists at all: a plan rides on a root post.
  bool get showPlan => flagPlan && !isReply && !isQuote;

  /// The GIF button exists at all.
  bool get showGif => flagGif && mediaOn;

  /// A poll disables photos, GIF and Schedule; a schedule disables the poll
  /// and the GIF (SchedulePost refuses GIF media, VALIDATION `media_ids`); a
  /// GIF disables photos, the poll and Schedule; photos disable the GIF and
  /// the poll.
  ComposerBlock get poll {
    if (hasVideo) return ComposerBlock.hasVideo;
    if (hasPlan) return ComposerBlock.hasPlan;
    if (scheduled) return ComposerBlock.scheduled;
    if (hasGif) return ComposerBlock.hasGif;
    if (hasPhotos) return ComposerBlock.hasPhotos;
    return ComposerBlock.none;
  }

  ComposerBlock get gif {
    if (hasVideo) return ComposerBlock.hasVideo;
    if (hasPoll) return ComposerBlock.hasPoll;
    if (hasPhotos) return ComposerBlock.hasPhotos;
    if (hasGif) return ComposerBlock.hasGif; // one GIF per post
    if (scheduled) return ComposerBlock.scheduled;
    return ComposerBlock.none;
  }

  /// A plan excludes a poll and a schedule, as they exclude it. With one
  /// attached the button stays on, to choose another.
  ComposerBlock get plan {
    if (hasPoll) return ComposerBlock.hasPoll;
    if (scheduled) return ComposerBlock.scheduled;
    return ComposerBlock.none;
  }

  ComposerBlock get photo {
    if (hasVideo) return ComposerBlock.hasVideo;
    if (hasPoll) return ComposerBlock.hasPoll;
    if (hasGif) return ComposerBlock.hasGif;
    return ComposerBlock.none;
  }

  /// A video stands alone: no poll, no schedule, and nothing else attached.
  ComposerBlock get video {
    if (hasPoll) return ComposerBlock.hasPoll;
    if (scheduled) return ComposerBlock.scheduled;
    if (hasVideo) return ComposerBlock.hasVideo;
    if (hasGif) return ComposerBlock.hasGif;
    if (hasPhotos) return ComposerBlock.hasPhotos;
    return ComposerBlock.none;
  }

  ComposerBlock get schedule {
    if (hasPlan) return ComposerBlock.hasPlan;
    if (hasPoll) return ComposerBlock.hasPoll;
    if (hasVideo) return ComposerBlock.hasVideo;
    if (hasGif) return ComposerBlock.hasGif;
    if (inCommunity) return ComposerBlock.inCommunity;
    return ComposerBlock.none;
  }
}
