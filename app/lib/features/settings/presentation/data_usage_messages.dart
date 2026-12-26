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

/// The Settings row's subtitle.
const kDataUsageRowSubtitle = 'Data saver, image quality, autoplay';
