import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/video/mp4_compact.dart';
import 'package:flutter_test/flutter_test.dart';

/// The muxer reserves room for the index at the front of the file and leaves
/// what it did not use as a `free` box between the index and the samples.
/// The player jumps any gap over 256 KiB with a second request, so the clip
/// starts a round trip later; [withoutFreeBoxes] closes the gap.

Uint8List _box(String type, List<int> payload) {
  final out = BytesBuilder()
    ..add(_u32(8 + payload.length))
    ..add(ascii.encode(type))
    ..add(payload);
  return out.toBytes();
}

/// A full box: version and flags, then [payload].
Uint8List _fullBox(String type, List<int> payload) =>
    _box(type, [0, 0, 0, 0, ...payload]);

List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
List<int> _u64(int v) => [..._u32(v ~/ 0x100000000), ..._u32(v & 0xffffffff)];

/// A moov whose one track has chunks at [offsets], as `co64` when [wide].
Uint8List _moov(
  List<int> offsets, {
  bool wide = false,
  List<int> extra = const [],
}) {
  final table = wide
      ? _fullBox('co64', [
          ..._u32(offsets.length),
          for (final o in offsets) ..._u64(o),
        ])
      : _fullBox('stco', [
          ..._u32(offsets.length),
          for (final o in offsets) ..._u32(o),
        ]);
  final stbl = _box('stbl', [
    ..._fullBox('stsz', _u32(0) + _u32(0)),
    ...table,
    ...extra,
  ]);
  return _box('moov', _box('trak', _box('mdia', _box('minf', stbl))));
}

/// A sample at each chunk: a marker that says where it is.
const _markers = ['AAAA', 'BBBB', 'CCCC'];

Uint8List _mdat() => _box('mdat', ascii.encode(_markers.join()));

/// The chunk offsets the file's moov holds.
List<int> _offsets(Uint8List file) {
  final data = ByteData.sublistView(file);
  for (final (type, width) in [('stco', 4), ('co64', 8)]) {
    final at = _find(file, type);
    if (at < 0) continue;
    // size, type, version and flags, then the entry count.
    final count = data.getUint32(at + 12);
    return [
      for (var i = 0; i < count; i++)
        width == 4
            ? data.getUint32(at + 16 + i * 4)
            : data.getUint32(at + 16 + i * 8) * 0x100000000 +
                  data.getUint32(at + 20 + i * 8),
    ];
  }
  return const [];
}

/// Where the box of [type] starts (its size field), or -1.
int _find(Uint8List file, String type) {
  final name = ascii.encode(type);
  outer:
  for (var i = 4; i + 4 <= file.length; i++) {
    for (var j = 0; j < 4; j++) {
      if (file[i + j] != name[j]) continue outer;
    }
    return i - 4;
  }
  return -1;
}

/// The top-level boxes, in order.
List<String> _layout(Uint8List file) {
  final data = ByteData.sublistView(file);
  final types = <String>[];
  for (var at = 0; at + 8 <= file.length;) {
    types.add(ascii.decode(file.sublist(at + 4, at + 8)));
    at += data.getUint32(at);
  }
  return types;
}

/// Each chunk offset still points at its marker.
void _expectChunksIntact(Uint8List file) {
  final offsets = _offsets(file);
  expect(offsets, hasLength(_markers.length));
  for (final (i, offset) in offsets.indexed) {
    expect(ascii.decode(file.sublist(offset, offset + 4)), _markers[i]);
  }
}

/// ftyp, moov, [free], mdat: the muxer's layout when the index fits the
/// space it reserved.
Uint8List _streamable({
  int free = 1000,
  bool wide = false,
  List<int> extra = const [],
}) {
  final ftyp = _box('ftyp', ascii.encode('isom\x00\x00\x02\x00isom'));
  // The moov's size does not depend on the offsets, so measure it first.
  final moovSize = _moov([0, 0, 0], wide: wide, extra: extra).length;
  final mdatStart = ftyp.length + moovSize + (free > 0 ? free : 0);
  final offsets = [for (var i = 0; i < 3; i++) mdatStart + 8 + i * 4];
  return Uint8List.fromList([
    ...ftyp,
    ..._moov(offsets, wide: wide, extra: extra),
    if (free > 0) ..._box('free', List.filled(free - 8, 0)),
    ..._mdat(),
  ]);
}

void main() {
  test('the free box between the index and the samples is dropped and the '
      'chunk offsets follow', () {
    final file = _streamable(free: 390376);
    _expectChunksIntact(file);

    final compact = withoutFreeBoxes(file);
    expect(_layout(compact), ['ftyp', 'moov', 'mdat']);
    expect(compact.length, file.length - 390376);
    _expectChunksIntact(compact);
  });

  test('64-bit chunk offsets follow too', () {
    final compact = withoutFreeBoxes(_streamable(wide: true));
    expect(_layout(compact), ['ftyp', 'moov', 'mdat']);
    _expectChunksIntact(compact);
  });

  test('an index written after the samples (it did not fit the reserved '
      'space) keeps pointing at them', () {
    final ftyp = _box('ftyp', ascii.encode('isom\x00\x00\x02\x00isom'));
    final free = _box('free', List.filled(5000, 0));
    final mdatStart = ftyp.length + free.length;
    final offsets = [for (var i = 0; i < 3; i++) mdatStart + 8 + i * 4];
    final file = Uint8List.fromList([
      ...ftyp,
      ...free,
      ..._mdat(),
      ..._moov(offsets),
    ]);
    _expectChunksIntact(file);

    final compact = withoutFreeBoxes(file);
    expect(_layout(compact), ['ftyp', 'mdat', 'moov']);
    _expectChunksIntact(compact);
  });

  test('a file without free space comes back as it was', () {
    final file = _streamable(free: 0);
    expect(withoutFreeBoxes(file), same(file));
  });

  test('a fragmented file is left alone', () {
    final file = Uint8List.fromList([
      ..._streamable(),
      ..._box('moof', _fullBox('mfhd', _u32(1))),
    ]);
    expect(withoutFreeBoxes(file), same(file));
  });

  test('a file with offsets it does not move is left alone', () {
    final file = _streamable(extra: _fullBox('saio', _u32(0)));
    expect(withoutFreeBoxes(file), same(file));
  });

  test('a truncated file is left alone', () {
    final file = _streamable();
    final cut = Uint8List.sublistView(file, 0, file.length - 3);
    expect(withoutFreeBoxes(cut), same(cut));
  });

  test('a file whose chunks point into the free space is left alone', () {
    final ftyp = _box('ftyp', ascii.encode('isom\x00\x00\x02\x00isom'));
    final moovSize = _moov([0, 0, 0]).length;
    final freeStart = ftyp.length + moovSize;
    final file = Uint8List.fromList([
      ...ftyp,
      ..._moov([freeStart + 10, freeStart + 20, freeStart + 30]),
      ..._box('free', List.filled(100, 0)),
      ..._mdat(),
    ]);
    expect(withoutFreeBoxes(file), same(file));
  });
}
