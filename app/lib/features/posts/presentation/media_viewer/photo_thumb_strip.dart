import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;

/// How much larger a thumbnail's tap box is than the thumbnail; neighbouring
/// boxes touch.
const double _kBoxInset = 8;

/// The drawn thumbnail on a phone.
const double _kThumb = 40;

const double _kRadius = 4;

/// The other thumbnails are dimmed to this opacity.
const double _kDimmed = 0.5;

/// The row of small thumbnails above the phone viewer's footer when a post
/// has several photos, as in X: 40 dp squares in 48 dp tap boxes, the
/// [current] one (zero-based) centred and at full opacity, the others
/// dimmed. A tap calls [onSelect] with that item's index.
///
/// The row scrolls. Its side padding is half the width less half a box, so
/// item `i` is centred at scroll offset `i * 48`: it opens there and moves
/// there when [current] changes (a jump under reduced motion).
///
/// Tablets and desktop pass their own [thumb]: the current one then has a
/// white ring, and thumbnails that all fit stand still in the middle.
class PhotoThumbStrip extends StatefulWidget {
  const PhotoThumbStrip({
    super.key,
    required this.media,
    required this.current,
    required this.onSelect,
    this.thumb,
  });

  final List<common.MediaRef> media;

  /// The item shown, zero-based.
  final int current;

  final ValueChanged<int> onSelect;

  /// The size of a thumbnail on tablets and desktop; null on a phone.
  final double? thumb;

  /// The size of one tap box.
  double get box => (thumb ?? _kThumb) + _kBoxInset;

  @override
  State<PhotoThumbStrip> createState() => _PhotoThumbStripState();
}

class _PhotoThumbStripState extends State<PhotoThumbStrip> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: widget.current * widget.box,
  );

  @override
  void didUpdateWidget(PhotoThumbStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current == oldWidget.current || !_scroll.hasClients) return;
    final target = widget.current * widget.box;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: AppMotion.expoOutShort,
        curve: AppMotion.expoOut,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    final box = widget.box;
    return SizedBox(
      height: box,
      child: LayoutBuilder(
        builder: (context, constraints) {
          Widget thumb(int i) => _Thumb(
            key: ValueKey('photo-thumb-$i'),
            item: media[i],
            index: i,
            count: media.length,
            selected: i == widget.current,
            onTap: () => widget.onSelect(i),
            size: widget.thumb ?? _kThumb,
            ringed: widget.thumb != null,
          );
          if (widget.thumb != null &&
              media.length * box <= constraints.maxWidth) {
            return Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [for (var i = 0; i < media.length; i++) thumb(i)],
              ),
            );
          }
          return ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            itemExtent: box,
            padding: EdgeInsets.symmetric(
              horizontal: math.max(0, (constraints.maxWidth - box) / 2),
            ),
            itemCount: media.length,
            itemBuilder: (context, i) => thumb(i),
          );
        },
      ),
    );
  }
}

/// One tap box holding the rounded thumbnail of [size], with a white ring
/// around the selected one when [ringed].
class _Thumb extends StatelessWidget {
  const _Thumb({
    super.key,
    required this.item,
    required this.index,
    required this.count,
    required this.selected,
    required this.onTap,
    required this.size,
    required this.ringed,
  });

  final common.MediaRef item;
  final int index;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final double size;
  final bool ringed;

  /// The still to draw: the thumbnail, else (for a photo) the photo itself.
  /// A GIF or a video without a still draws nothing rather than the moving
  /// file.
  String get _url {
    if (item.thumbUrl.isNotEmpty) return item.thumbUrl;
    final moving =
        item.contentType == kGifContentType ||
        item.contentType == kVideoContentType;
    return moving ? '' : item.url;
  }

  @override
  Widget build(BuildContext context) {
    const square = ColoredBox(color: AppPhotoPanel.pill);
    final url = _url;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: 'Photo ${index + 1} of $count',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: size + _kBoxInset,
          child: Container(
            alignment: Alignment.center,
            margin: const EdgeInsets.all(1),
            foregroundDecoration: ringed && selected
                ? BoxDecoration(
                    border: Border.all(
                      color: AppColors.onPhotoBackground,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.thumb),
                  )
                : null,
            child: Opacity(
              opacity: selected ? 1 : _kDimmed,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  ringed ? AppRadius.tag : _kRadius,
                ),
                child: SizedBox.square(
                  dimension: size,
                  child: url.isEmpty
                      ? square
                      : AppNetworkImage(
                          url,
                          decodeWidth:
                              (size * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          placeholder: square,
                          errorBuilder: (_) => square,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
