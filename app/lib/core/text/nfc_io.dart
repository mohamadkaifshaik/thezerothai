import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// [text] in Normalization Form C.
String nfc(String text) => unorm.nfc(text);
