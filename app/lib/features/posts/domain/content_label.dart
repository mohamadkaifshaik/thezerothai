import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart' as pb;

/// Wire name of `FEATURE_CONTENT_LABELS` in `GetMeResponse.enabled_features`.
const kFeatureContentLabels = 'content_labels';

/// Wire name of `FEATURE_CONTENT_DISCLOSURE` in `GetMeResponse.enabled_features`.
const kFeatureContentDisclosure = 'content_disclosure';

/// Wire name of `FEATURE_FEED_EXPLAINER` in `GetMeResponse.enabled_features`.
const kFeatureFeedExplainer = 'feed_explainer';

/// Wire name of `FEATURE_TRANSPARENT_REPLIES` in `GetMeResponse.enabled_features`.
const kFeatureTransparentReplies = 'transparent_replies';

/// Bit 8 of `MediaRef.video_labels` discloses AI-generated video.
const kVideoLabelAiBit = 8;

/// Author-chosen content classification for a post.
enum PostContentLabel {
  none,
  fact,
  opinion,
  rumor,
  humor,
  question;

  pb.ContentLabel get wire => switch (this) {
    PostContentLabel.none => pb.ContentLabel.CONTENT_LABEL_UNSPECIFIED,
    PostContentLabel.fact => pb.ContentLabel.CONTENT_LABEL_FACT,
    PostContentLabel.opinion => pb.ContentLabel.CONTENT_LABEL_OPINION,
    PostContentLabel.rumor => pb.ContentLabel.CONTENT_LABEL_RUMOR,
    PostContentLabel.humor => pb.ContentLabel.CONTENT_LABEL_HUMOR,
    PostContentLabel.question => pb.ContentLabel.CONTENT_LABEL_QUESTION,
  };

  String get displayLabel => switch (this) {
    PostContentLabel.none => 'No label',
    PostContentLabel.fact => 'Fact',
    PostContentLabel.opinion => 'Opinion',
    PostContentLabel.rumor => 'Rumor',
    PostContentLabel.humor => 'Humor',
    PostContentLabel.question => 'Question',
  };

  static PostContentLabel fromWire(pb.ContentLabel wire) => switch (wire) {
    pb.ContentLabel.CONTENT_LABEL_FACT => PostContentLabel.fact,
    pb.ContentLabel.CONTENT_LABEL_OPINION => PostContentLabel.opinion,
    pb.ContentLabel.CONTENT_LABEL_RUMOR => PostContentLabel.rumor,
    pb.ContentLabel.CONTENT_LABEL_HUMOR => PostContentLabel.humor,
    pb.ContentLabel.CONTENT_LABEL_QUESTION => PostContentLabel.question,
    _ => PostContentLabel.none,
  };
}

/// Returns true when [media] carries an AI-generated disclosure (explicit
/// `is_ai_generated`, video label bit 8, or legacy fallback [postMadeWithAi]).
bool mediaHasAiDisclosure(common.MediaRef media, {bool postMadeWithAi = false}) {
  return media.isAiGenerated ||
      (media.videoLabels & kVideoLabelAiBit) != 0 ||
      postMadeWithAi;
}
