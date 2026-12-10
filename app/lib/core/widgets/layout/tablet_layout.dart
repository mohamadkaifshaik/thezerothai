import 'package:flutter/widgets.dart';

import '../shell/shell_geometry.dart';

/// The tablet layout is in effect for the window of [context] now: a window
/// 600-1199 dp wide. Pages outside the shell (the composer, the photo viewer,
/// the article editor) take their tablet presentation from it; phones and
/// desktop keep their own.
///
/// [listen] subscribes [context] to the window size (a build); off, it reads
/// it once (a route's transition, an event handler).
bool tabletLayoutAt(BuildContext context, {bool listen = true}) {
  final size = listen
      ? MediaQuery.sizeOf(context)
      : context.getInheritedWidgetOfExactType<MediaQuery>()?.data.size;
  return size != null && ShellBand.of(size.width).isTablet;
}
