import 'dart:typed_data';

/// [file] without its top-level `free` and `skip` boxes, with every chunk
/// offset (`stco`, `co64`) moved to match.
///
/// The muxer reserves room for the index (`moov`) at the front of the file
/// and leaves what it did not use as a `free` box between the index and the
/// samples, about 390 KB for a short clip. The player jumps a gap over
/// 256 KiB with a second request, so every clip started a server round trip
/// later than it had to.
///
/// Returns [file] itself when there is nothing to drop or the file holds
/// anything this does not understand (fragments, other offset tables, a
/// malformed box): a clip is never made worse.
Uint8List withoutFreeBoxes(Uint8List file) {
  final boxes = _children(file, 0, file.length);
  if (boxes == null) return file;
  const known = {'ftyp', 'moov', 'mdat', 'free', 'skip', 'wide'};
  if (boxes.any((box) => !known.contains(box.type))) return file;
  final moovs = boxes.where((box) => box.type == 'moov').toList();
  if (moovs.length != 1) return file;
  final dropped = [
    for (final box in boxes)
      if (box.type == 'free' || box.type == 'skip') box,
  ];
  if (dropped.isEmpty) return file;

  final moov = moovs.single;
  final tables = <_Box>[];
  if (!_collectChunkTables(file, moov, tables) || tables.isEmpty) return file;

  // The moov is copied and its offsets rewritten in the copy.
  final newMoov = Uint8List.fromList(
    Uint8List.sublistView(file, moov.start, moov.end),
  );
  final view = ByteData.sublistView(newMoov);
  for (final table in tables) {
    final wide = table.type == 'co64';
    final at = table.start - moov.start;
    final count = view.getUint32(at + 12);
    final width = wide ? 8 : 4;
    if (16 + count * width > table.size) return file;
    for (var i = 0; i < count; i++) {
      final entry = at + 16 + i * width;
      final offset = wide ? _getUint64(view, entry) : view.getUint32(entry);
      var shift = 0;
      for (final gap in dropped) {
        if (offset >= gap.end) {
          shift += gap.size;
        } else if (offset >= gap.start) {
          // A chunk inside the free space: not a layout this understands.
          return file;
        }
      }
      if (wide) {
        _setUint64(view, entry, offset - shift);
      } else {
        view.setUint32(entry, offset - shift);
      }
    }
  }

  final out = BytesBuilder(copy: false);
  for (final box in boxes) {
    if (dropped.contains(box)) continue;
    out.add(
      box == moov ? newMoov : Uint8List.sublistView(file, box.start, box.end),
    );
  }
  return out.toBytes();
}

/// Boxes whose children hold chunk offset tables.
const _containers = {'moov', 'trak', 'mdia', 'minf', 'stbl'};

/// Offset tables this does not move: fragments and sample auxiliary data.
const _unsupported = {'mvex', 'saio', 'moof', 'iloc'};

/// Adds the `stco` and `co64` boxes under [box] to [tables]; false when the
/// box is malformed or holds offsets this cannot move.
bool _collectChunkTables(Uint8List file, _Box box, List<_Box> tables) {
  final children = _children(file, box.start + box.header, box.end);
  if (children == null) return false;
  for (final child in children) {
    if (_unsupported.contains(child.type)) return false;
    if (child.type == 'stco' || child.type == 'co64') {
      if (child.size < 16) return false;
      tables.add(child);
    } else if (_containers.contains(child.type)) {
      if (!_collectChunkTables(file, child, tables)) return false;
    }
  }
  return true;
}

/// The boxes laid end to end from [start] to [end], or null when they do not
/// tile that range exactly.
List<_Box>? _children(Uint8List file, int start, int end) {
  final data = ByteData.sublistView(file);
  final boxes = <_Box>[];
  var at = start;
  while (at < end) {
    if (end - at < 8) return null;
    var size = data.getUint32(at);
    var header = 8;
    if (size == 1) {
      if (end - at < 16) return null;
      size = _getUint64(data, at + 8);
      header = 16;
    } else if (size == 0) {
      size = end - at;
    }
    if (size < header || size > end - at) return null;
    final type = String.fromCharCodes(file, at + 4, at + 8);
    boxes.add(_Box(type, at, size, header));
    at += size;
  }
  return boxes;
}

int _getUint64(ByteData data, int at) =>
    data.getUint32(at) * 0x100000000 + data.getUint32(at + 4);

void _setUint64(ByteData data, int at, int value) {
  data.setUint32(at, value ~/ 0x100000000);
  data.setUint32(at + 4, value % 0x100000000);
}

class _Box {
  const _Box(this.type, this.start, this.size, this.header);

  final String type;
  final int start;
  final int size;
  final int header;

  int get end => start + size;
}
