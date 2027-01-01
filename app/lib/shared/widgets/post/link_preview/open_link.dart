import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../primitives/feedback/app_snack.dart';

/// Opens an HTTP(S) link in the external browser (a new tab on web). False
/// when it could not, or for any other scheme: links come from other people,
/// and in an encrypted chat no server has checked them.
Future<bool> launchExternalLink(Uri uri) async {
  if (!(uri.isScheme('https') || uri.isScheme('http')) || uri.host.isEmpty) {
    return false;
  }
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}

/// [launchExternalLink], and says so when the link did not open.
Future<void> openExternalLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (await launchExternalLink(uri)) return;
  if (messenger != null && messenger.mounted) {
    messenger.showAppSnack("Couldn't open link.");
  }
}

/// Whether [uri] is a link to this app, whose public address is [origin].
bool isOwnLink(Uri uri, String? origin) =>
    origin != null &&
    (uri.isScheme('https') || uri.isScheme('http')) &&
    uri.host.isNotEmpty &&
    uri.origin == origin;

/// The page a link to this app opens in it, or null for an address that is not
/// one people share (`AppRouter.deepLinkTarget`'s list, so a link in a post
/// never leads into Settings).
String? inAppPathOf(Uri uri) => AppRouter.deepLinkTarget(
  Uri(
    path: uri.path,
    query: uri.hasQuery ? uri.query : null,
    fragment: uri.hasFragment ? uri.fragment : null,
  ),
);

/// Opens a link of a post: one to this app opens its page here, every other
/// one the browser.
Future<void> openLink(BuildContext context, Uri uri) async {
  final origin = context
      .getInheritedWidgetOfExactType<ShareLinksScope>()
      ?.links
      ?.origin;
  final router = GoRouter.maybeOf(context);
  final path = router != null && isOwnLink(uri, origin)
      ? inAppPathOf(uri)
      : null;
  if (path == null) return openExternalLink(context, uri);
  unawaited(router!.push<void>(path));
}
