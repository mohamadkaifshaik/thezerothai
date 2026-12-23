import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../photo_editor/editor_chrome.dart';

/// The clip's cover, as it shows before the video plays: the [image], or the
/// frame at [at]. The nearest of [frames] stands in until [frameAt] has read
/// the frame itself; without it (a small picture) it is enough.
class CoverPreview extends StatefulWidget {
  const CoverPreview({
    super.key,
    required this.image,
    required this.at,
    required this.duration,
    required this.frames,
    this.frameAt,
  });

  final Uint8List? image;
  final Duration at;
  final Duration duration;
  final List<Uint8List> frames;
  final Future<Uint8List?> Function(Duration at)? frameAt;

  @override
  State<CoverPreview> createState() => _CoverPreviewState();
}

class _CoverPreviewState extends State<CoverPreview> {
  Timer? _wait;
  Uint8List? _frame;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(CoverPreview old) {
    super.didUpdateWidget(old);
    if (old.at == widget.at && old.image == widget.image) return;
    _frame = null;
    _read();
  }

  /// Reads the frame once the choice rests: a drag passes many.
  void _read() {
    _wait?.cancel();
    final frameAt = widget.frameAt;
    if (frameAt == null || widget.image != null) return;
    final at = widget.at;
    _wait = Timer(const Duration(milliseconds: 300), () async {
      Uint8List? frame;
      try {
        frame = await frameAt(at);
      } catch (_) {
        // The nearest frame of the strip stays.
      }
      if (mounted && at == widget.at) setState(() => _frame = frame);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  Uint8List? get _nearest {
    final frames = widget.frames;
    final total = widget.duration.inMilliseconds;
    if (frames.isEmpty || total <= 0) return null;
    final i = widget.at.inMilliseconds * frames.length ~/ total;
    return frames[i.clamp(0, frames.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.image ?? _frame ?? _nearest;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.thumb),
        child: ColoredBox(
          color: EditorColors.button,
          child: shown == null
              ? const SizedBox.expand()
              : SizedBox.expand(
                  child: Image.memory(
                    shown,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
        ),
      ),
    );
  }
}
