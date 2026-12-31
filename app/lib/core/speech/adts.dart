import 'dart:typed_data';

const _rates = [
  96000,
  88200,
  64000,
  48000,
  44100,
  32000,
  24000,
  22050,
  16000,
  12000,
  11025, //
  8000, 7350,
];

/// The first [longest] of [sound], cut at a frame, when all of it is AAC in ADTS
/// frames, as our Android app records it. Null for anything else.
///
/// A frame says how long it is and how many samples it holds, so this is known
/// without decoding: a small file somebody else made can hold days of silence.
Uint8List? adtsUpTo(Uint8List sound, Duration longest) {
  var at = 0;
  var cut = -1;
  var micros = 0.0;
  while (at < sound.length) {
    if (at + 7 > sound.length) return null;
    // Twelve bits set, and the two of the layer not: MP3 has those.
    if (sound[at] != 0xff || sound[at + 1] & 0xf6 != 0xf0) return null;
    final rate = sound[at + 2] >> 2 & 0x0f;
    if (rate >= _rates.length) return null;
    final length =
        (sound[at + 3] & 3) << 11 | sound[at + 4] << 3 | sound[at + 5] >> 5;
    if (length < 7 || at + length > sound.length) return null;
    final blocks = (sound[at + 6] & 3) + 1;
    micros += blocks * 1024 * Duration.microsecondsPerSecond / _rates[rate];
    if (cut < 0 && micros > longest.inMicroseconds) cut = at;
    at += length;
  }
  if (at == 0) return null;
  return cut < 0 ? sound : Uint8List.sublistView(sound, 0, cut);
}
