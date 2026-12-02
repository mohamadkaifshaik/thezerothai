import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart' show ProviderNotFoundException;

import '../feature_flags/feature_flags.dart';
import '../feature_flags/ui_shell_feature_flag.dart';
import 'shell_geometry.dart';

/// Unified tablet/desktop shell layout is active whenever `ui_shell` is on.
/// False without an `OnboardingBloc` above [context] (standalone widget tests).
///
/// [listen] subscribes [context] to the flag (a build); off, it reads it once
/// (a route's transition, an event handler).
bool tabletFlagsOn(BuildContext context, {bool listen = true}) {
  try {
    return listen
        ? isFeatureEnabled(context, kFeatureUiShell)
        : featureEnabledSnapshot(context, kFeatureUiShell);
  } on ProviderNotFoundException {
    return false;
  }
}

/// The tablet layout is in effect for the window of [context] now: both
/// flags ([tabletFlagsOn]) and a window 600-1199 dp wide. Pages outside the
/// shell (the composer, the photo viewer, the article editor) take their
/// tablet presentation from it; phones, desktop (ruling R-1) and either flag
/// off keep today's.
bool tabletLayoutAt(BuildContext context, {bool listen = true}) =>
    ShellBand.of(MediaQuery.sizeOf(context).width).isTablet &&
    tabletFlagsOn(context, listen: listen);
