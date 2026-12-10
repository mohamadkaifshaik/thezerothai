import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The matched location of the go_router page that [context] is built in,
/// or null when there is none: no go_router page above (a dialog's own
/// navigator), or the page's route is no longer active.
///
/// The second case matters. A page that go_router has just removed (the
/// outgoing page of a `go`, still mounted for its exit transition) is no
/// longer in the router's registry, and `GoRouterState.of` then walks up to
/// the enclosing navigator and asks `Navigator.maybeOf` for that navigator's
/// own context, which returns the same navigator again: an endless loop that
/// froze the web app when a widget mounted in the outgoing page called it
/// (go_router 18.1.5 and 18.2.0). Checking `isActive` first keeps that page
/// from ever reaching it.
String? pageLocationOf(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return null;
  try {
    return GoRouterState.of(context).matchedLocation;
  } on GoError {
    return null;
  }
}
