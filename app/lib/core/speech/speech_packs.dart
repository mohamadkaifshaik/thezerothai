import 'speech_languages.dart';

/// One file of the speech engine (`tinyasr`), as it is downloaded.
///
/// Its hash is part of the app: a file that is not exactly this one is never
/// kept, whoever put it on the server. The files are those of
/// `TelegramMessenger/TinyASR` on Hugging Face at revision [kSpeechModelsFrom],
/// copied to our own bucket by `scripts/asr/publish-models.sh`, which reads this
/// list. To take newer ones, change the revision, sizes and hashes here.
class SpeechPack {
  const SpeechPack({
    required this.id,
    required this.file,
    required this.bytes,
    required this.sha256,
  });

  final String id;

  /// Its name on the server: gzipped.
  final String file;

  /// The size and the hash of the gzipped [file].
  final int bytes;
  final String sha256;

  /// What it is kept under on this device. A pack with new content has a new
  /// key, so the old one is known to be old.
  String get key => '$id-${sha256.substring(0, 8)}';

  @override
  String toString() => 'SpeechPack($key)';
}

/// Where the files come from.
const kSpeechModelsFrom = '0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239';

/// Finds speech in sound (Silero VAD, MIT licence).
const kSpeechFinder = SpeechPack(
  id: 'vad',
  file: 'silero_vad.onnx.gz',
  bytes: 1936861,
  sha256: '4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13',
);

/// Tells which language is spoken (tinylid).
const kLanguageFinder = SpeechPack(
  id: 'lid',
  file: 'tinylid.bin.gz',
  bytes: 3877996,
  sha256: '40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876',
);

/// Puts paragraphs into a long text (tinypar).
const kParagraphFinder = SpeechPack(
  id: 'par',
  file: 'tinypar.tpar.gz',
  bytes: 714826,
  sha256: 'cc84c450dd4e4fd84932e09f1e4154cced22ce2026a2e949d26ceeca072a4d50',
);

/// What every language needs, 6.5 MB together.
const kSpeechHelpers = [kSpeechFinder, kLanguageFinder, kParagraphFinder];

/// The languages. A person downloads only the ones they use.
const kSpeechPacks = [
  SpeechPack(
    id: 'hi-mr-ur',
    file: 'hi-mr-ur.tzf.gz',
    bytes: 31845582,
    sha256: 'e3e961db0dfb0fc7508b70015280a1e7aae97d5a458840ca08b7d475e59a94ed',
  ),
  SpeechPack(
    id: 'bn',
    file: 'bn.tzf.gz',
    bytes: 35834382,
    sha256: 'acf676cdf33b97072f83224a5af7af105f1a4d86d7e448b6a4afc5d387cba791',
  ),
  SpeechPack(
    id: 'gu-pa-or-as',
    file: 'gu-bn-pa-si-or-as.tzf.gz',
    bytes: 38290793,
    sha256: '5199fb8981ed019731d7baa1b078043607814b9c10ee76f0ef741a4583d9c83d',
  ),
  SpeechPack(
    id: 'ta-te-kn-ml',
    file: 'ta-te-kn-ml.tzf.gz',
    bytes: 38749394,
    sha256: '650a602c38c3472f0edc7aed79419fa059dc1b8887dc2e49e2333503add04853',
  ),
  SpeechPack(
    id: 'en-ru-uk',
    file: 'en-ru-uk.tzf.gz',
    bytes: 33400935,
    sha256: '5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53',
  ),
  SpeechPack(
    id: 'es-it-pt',
    file: 'en-es-it-pt.tzf.gz',
    bytes: 32201841,
    sha256: '7f2dcfcf16abd076769291aff538afa48ae08697c1ec69b90c7b9896f28b2e20',
  ),
  SpeechPack(
    id: 'fr-de',
    file: 'fr-de.tzf.gz',
    bytes: 32274593,
    sha256: 'bad824503ae2250abab9004e36e863746e540209e01200a2294314e185a6b226',
  ),
  SpeechPack(
    id: 'ar',
    file: 'ar.tzf.gz',
    bytes: 31288180,
    sha256: 'ab77dcb6a17fd2b4b0d0ecf1534f6b1147ab28dbabcd6e5a4c4340bdd5eeb4e3',
  ),
  SpeechPack(
    id: 'zh',
    file: 'zh.tzf.gz',
    bytes: 37248428,
    sha256: '533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59',
  ),
  SpeechPack(
    id: 'yue',
    file: 'yue.tzf.gz',
    bytes: 39728127,
    sha256: '8e7cce5aed5c546930259bb7f0eb5073b72194c2a403775b5b30e00c32fec29e',
  ),
  SpeechPack(
    id: 'ja',
    file: 'ja.tzf.gz',
    bytes: 38764152,
    sha256: 'a45ae9ceefd835f445129186d305162ee40a2c7603b2c8bd762e4a51cbb303d7',
  ),
  SpeechPack(
    id: 'ko',
    file: 'ko.tzf.gz',
    bytes: 37771646,
    sha256: '90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0',
  ),
  SpeechPack(
    id: 'id-ms',
    file: 'id-ms.tzf.gz',
    bytes: 31307736,
    sha256: '5f4dc3a9a59b4ffbac3dfcef3cbd487c1859cb3967f38c1400e7a85230ae7eac',
  ),
  SpeechPack(
    id: 'vi',
    file: 'vi.tzf.gz',
    bytes: 36794068,
    sha256: '57435cb0ccc03aabd571b15fe550dcb5474f7abc75d4e7f541aaa7d5cf6d25fe',
  ),
  SpeechPack(
    id: 'th-lo',
    file: 'th-lo.tzf.gz',
    bytes: 36804870,
    sha256: '0293cfe94a3a344c308365e348570427d6436f7bcc737da961d69eedc4c2b7d8',
  ),
  SpeechPack(
    id: 'tr-az',
    file: 'tr-az.tzf.gz',
    bytes: 31313496,
    sha256: '8c24de3262e4615cb0734a32be7ebf9e48eaddf60d9a9bfd4f95d16bb0691a78',
  ),
  SpeechPack(
    id: 'fa',
    file: 'fa.tzf.gz',
    bytes: 35815690,
    sha256: '88dce8f9af55e337f325834222808017fe5764a35e5a8ac52375b4779808e71f',
  ),
  SpeechPack(
    id: 'am',
    file: 'am.tzf.gz',
    bytes: 36730123,
    sha256: '51a75b6df8bdc1b1d220015c5a9849499dfe63b8e1c59b7e9d4fa5777f6bb827',
  ),
  SpeechPack(
    id: 'pl-cs-sk',
    file: 'pl-cs-sk.tzf.gz',
    bytes: 31813763,
    sha256: '66ecf9a7b787e9dc77e8b1eb56357e38f309101ea8c531825b34961f8da891fd',
  ),
  SpeechPack(
    id: 'nl-sv-no-da-is-af',
    file: 'nl-sv-no-da-is-af.tzf.gz',
    bytes: 38278216,
    sha256: 'f3953e13b986071c11fc333ae6d9ca973fc0a67e9364fb5203e4ac7082e8d234',
  ),
];

/// The pack that writes [language].
SpeechPack speechPackOf(SpeechLanguage language) =>
    kSpeechPacks.firstWhere((p) => p.id == language.packId);
