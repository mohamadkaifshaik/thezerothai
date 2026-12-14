import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../shared/media/media_cache_key.dart';
import '../../../media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;

/// The tap box of one thumbnail; neighbouring boxes touch.
const double _kBox = 48;

/// The drawn thumbnail inside its box.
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
class PhotoThumbStrip extends StatefulWidget {
  const PhotoThumbStrip({
    super.key,
    required this.media,
    required this.current,
    required this.onSelect,
  });

  final List<common.MediaRef> media;

  /// The item shown, zero-based.
  final int current;

  final ValueChanged<int> onSelect;

  @override
  State<PhotoThumbStrip> createState() => _PhotoThumbStripState();
}

class _PhotoThumbStripState extends State<PhotoThumbStrip> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: widget.current * _kBox,
  );

  @override
  void didUpdateWidget(PhotoThumbStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current == oldWidget.current || !_scroll.hasClients) return;
    final target = widget.current * _kBox;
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
    return SizedBox(
      height: _kBox,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView.builder(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          itemExtent: _kBox,
          padding: EdgeInsets.symmetric(
            horizontal: math.max(0, (constraints.maxWidth - _kBox) / 2),
          ),
          itemCount: media.length,
          itemBuilder: (context, i) => _Thumb(
            key: ValueKey('photo-thumb-$i'),
            item: media[i],
            index: i,
            count: media.length,
            selected: i == widget.current,
            onTap: () => widget.onSelect(i),
          ),
        ),
      ),
    );
  }
}

/// One 48 dp tap box holding the 40 dp rounded thumbnail.
class _Thumb extends StatelessWidget {
  const _Thumb({
    super.key,
    required this.item,
    required this.index,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final common.MediaRef item;
  final int index;
  final int count;
  final bool selected;
  final VoidCallback onTap;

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
          dimension: _kBox,
          child: Center(
            child: Opacity(
              opacity: selected ? 1 : _kDimmed,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_kRadius),
                child: SizedBox.square(
                  dimension: _kThumb,
                  child: url.isEmpty
                      ? square
                      : CachedNetworkImage(
                          imageUrl: url,
                          cacheKey: stableMediaCacheKey(url),
                          imageRenderMethodForWeb: kMediaRenderMethodForWeb,
                          memCacheWidth:
                              (_kThumb * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          fit: BoxFit.cover,
                          placeholder: (_, _) => square,
                          errorWidget: (_, _, _) => square,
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
