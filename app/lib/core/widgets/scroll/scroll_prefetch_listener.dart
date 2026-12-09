import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../features/settings/presentation/bloc/data_usage_cubit.dart';
import 'scroll_constants.dart';

/// One full viewport of off-screen cache ahead so upcoming items and media
/// build and load before scrolling into view (on both Wi-Fi and mobile data,
/// unless Data saver is turned on).
ScrollCacheExtent scrollCacheExtentFor(BuildContext context) {
  final dataSaver = context.select<DataUsageCubit?, bool>(
    (c) => c?.state.dataSaver ?? false,
  );
  return dataSaver
      ? const ScrollCacheExtent.pixels(0)
      : const ScrollCacheExtent.viewport(1);
}

/// Triggers [onPrefetch] when the enclosing vertical scrollable crosses
/// [fraction] of its scrollable extent, avoiding loading stalls at the bottom.
class ScrollPrefetchListener extends StatelessWidget {
  const ScrollPrefetchListener({
    super.key,
    required this.enabled,
    required this.onPrefetch,
    required this.child,
    this.fraction = kPrefetchFraction,
  });

  /// Whether there is more content eligible to prefetch right now.
  final bool enabled;

  /// Called when the scroll position reaches [fraction] of `maxScrollExtent`.
  /// Cubits are expected to guard concurrent in-flight calls.
  final VoidCallback onPrefetch;

  /// Scroll extent fraction at which prefetch triggers (defaults to
  /// [kPrefetchFraction]).
  final double fraction;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (!enabled) return false;
        final metrics = notification.metrics;
        if (metrics.axis != Axis.vertical) return false;
        if (metrics.maxScrollExtent > 0 &&
            metrics.pixels >= fraction * metrics.maxScrollExtent) {
          onPrefetch();
        }
        return false;
      },
      child: child,
    );
  }
}
