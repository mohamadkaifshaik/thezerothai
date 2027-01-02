/// Copy of Settings > Data usage (`/settings/data-usage`).
const kDataUsageTitle = 'Data usage';

const kDataSaverTitle = 'Data saver';
const kDataSaverSubtitle = 'Sets everything below to Wi-Fi';

const kHighQualityImagesTitle = 'High-quality photos in feeds';
const kHighQualityImagesNote = 'Opening a post still loads the full photo';

const kHighQualityUploadsTitle = 'High-quality uploads';
const kHighQualityUploadsNote = 'When off, photos are sent smaller';

const kAutoplayTitle = 'Autoplay videos and GIFs';
const kAutoplayNote = 'They play muted while on screen';

/// Shown where the app cannot read the connection type (the web).
const kDataUsageWebNote =
    "On the web we can't always tell Wi-Fi from mobile data.";

/// The photos and messages kept on the device.
const kStorageTitle = 'Stored on this device';
const kStorageClearFailed = "Couldn't clear the photos. Try again.";
String storageClearLabel(String size) => 'Clear photos, $size';

/// The speech features' part of the page, and its sheet.
const kSpeechSettingsTitle = 'Speech to text';
const kSpeechSettingsSubtitle = 'Languages and downloads';
const kSpeechSettingsNote =
    'Speech is written down by this device. The sound is not sent anywhere '
    'for it.';
const kSpeechHeardTitle = 'Languages you hear';
const kSpeechHeardNote =
    'They are listened for first. Nothing is downloaded before you use it.';
const kSpeechStoredTitle = 'Downloaded';
const kSpeechNothingStored = 'Nothing downloaded.';
const kSpeechLicences = 'Licences';
const kSpeechDelete = 'Delete';
String speechDeleteLabel(String languages) => 'Delete $languages';
String speechDeleteTitle(String languages) => 'Delete $languages?';
const kSpeechDeleteNote = 'What was already written down stays.';
const kTranslationDeleteNote = 'What was already translated stays.';

/// The Settings row's subtitle.
const kDataUsageRowSubtitle = 'Data saver, image quality, autoplay';
