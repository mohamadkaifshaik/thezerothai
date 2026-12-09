import 'package:flutter/widgets.dart';

import 'media_link.dart';

/// An image whose link may have run out: when it fails on an expired link, a
/// new one is fetched once and the image is built again.
class ExpiringImage extends StatefulWidget {
  const ExpiringImage({
    super.key,
    required this.url,
    required this.freshLink,
    required this.builder,
  });

  final String url;
  final FreshLink? freshLink;

  /// Builds the image for [url]. Its error widget calls [renew]: true means a
  /// new link is on its way, so the failure is not shown.
  final Widget Function(String url, bool Function() renew) builder;

  @override
  State<ExpiringImage> createState() => _ExpiringImageState();
}

class _ExpiringImageState extends State<ExpiringImage> {
  late ClipLink _link = ClipLink(widget.url, widget.freshLink);
  bool _renewing = false;

  @override
  void didUpdateWidget(ExpiringImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _link = ClipLink(widget.url, widget.freshLink);
      _renewing = false;
    }
  }

  bool _renew() {
    if (_renewing) return true;
    if (!_link.mayRenew || !mediaLinkExpired(_link.current)) return false;
    _renewing = true;
    final link = _link;
    // Called while building: the fetch starts after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || link != _link) return;
      await link.renew();
      if (mounted && link == _link) setState(() => _renewing = false);
    });
    return true;
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    // The cache key ignores the signature: a new link needs a new image.
    key: ValueKey(_link.current),
    child: widget.builder(_link.current, _renew),
  );
}
