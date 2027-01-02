/// Speech turned into text on this device (`lib/core/speech`). The names are
/// those of `GetMe.enabled_features`. No RPC stands behind them: the flags only
/// show the UI, and nothing said or written ever reaches the server.
library;

/// Voice messages can be read as text (`FEATURE_LOCAL_VOICE_TRANSCRIBE`). The
/// server lists it only together with `messaging`.
const kFeatureLocalVoiceTranscribe = 'local_voice_transcribe';

/// The captions of a video are made on this device
/// (`FEATURE_LOCAL_VIDEO_CAPTIONS`). Without it the server makes them.
const kFeatureLocalVideoCaptions = 'local_video_captions';

/// Text can be spoken instead of typed (`FEATURE_LOCAL_DICTATION`).
const kFeatureLocalDictation = 'local_dictation';

/// What was written down can be translated on this device
/// (`FEATURE_LOCAL_TRANSLATION`): an extra of the others, which shows nothing
/// of its own.
const kFeatureLocalTranslation = 'local_translation';

/// All that write speech down: what they share (the languages, the downloads) shows while one
/// of them is on.
const kSpeechFeatures = {
  kFeatureLocalVoiceTranscribe,
  kFeatureLocalVideoCaptions,
  kFeatureLocalDictation,
};
