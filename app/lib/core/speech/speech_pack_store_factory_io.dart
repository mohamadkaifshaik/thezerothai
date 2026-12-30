import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'speech_pack_store.dart';
import 'speech_pack_store_io.dart';

/// In the app's own files, which the system does not clean up and no backup
/// takes (`res/xml/data_extraction_rules.xml`).
SpeechPackStore createPlatformSpeechPackStore() => FileSpeechPackStore(
  () async =>
      Directory('${(await getApplicationSupportDirectory()).path}/speech'),
);
