import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/app_config.dart' show kProdShareOrigin;
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../theme/app_theme.dart';

/// Production URL of the privacy policy, used on every platform except web
/// (web opens the copy hosted on the current origin — see [privacyPolicyUri]
/// — so local/dev Hosting previews link to their own build).
const String privacyPolicyUrl = 'https://dzeroth.com/privacy.html';

/// Origin that serves the static legal pages (privacy, terms, rules, about,
/// help) outside web. Defaults to production; bootstrap sets it to the build's
/// `AppConfig.shareOrigin`, so a dev build opens the dev copy of the pages.
String staticPagesOrigin = kProdShareOrigin;

/// Resolves the privacy policy URL for the current platform: `/privacy.html`
/// relative to the current origin on web (a static file, served by Firebase
/// Hosting ahead of the SPA rewrite — see `app/web/privacy.html`), or
/// [privacyPolicyUrl] everywhere else.
Uri privacyPolicyUri() {
  return kIsWeb
      ? Uri.base.resolve('/privacy.html')
      : Uri.parse('$staticPagesOrigin/privacy.html');
}

/// Opens the privacy policy in the system browser (a new tab on web, so
/// sign-up/sign-in form state is never lost). A launch failure is shown as a
/// snackbar rather than thrown — a broken link must never block sign-up.
Future<void> launchPrivacyPolicy(BuildContext context) => launchStaticPage(
  context,
  privacyPolicyUri(),
  "Couldn't open the Privacy Policy.",
);

/// Resolves the community rules page (`app/web/rules.html`) like
/// [privacyPolicyUri]: the current origin on web, production elsewhere.
Uri communityRulesUri() {
  return kIsWeb
      ? Uri.base.resolve('/rules.html#polls')
      : Uri.parse('$staticPagesOrigin/rules.html#polls');
}

/// Opens the community rules in the system browser: at the part about polls,
/// or [fromTheTop] (a decision that cites a rule).
Future<void> launchCommunityRules(
  BuildContext context, {
  bool fromTheTop = false,
}) => launchStaticPage(
  context,
  fromTheTop ? sitePageUri('rules') : communityRulesUri(),
  "Couldn't open the community rules.",
);

/// Resolves a static site page (`app/web/<name>.html`: terms, about, help) like
/// [privacyPolicyUri]: the current origin on web, production elsewhere.
Uri sitePageUri(String name) {
  return kIsWeb
      ? Uri.base.resolve('/$name.html')
      : Uri.parse('$staticPagesOrigin/$name.html');
}

/// Opens the Terms of Service in the system browser.
Future<void> launchTerms(BuildContext context) => launchStaticPage(
  context,
  sitePageUri('terms'),
  "Couldn't open the Terms of Service.",
);

/// Opens the About page in the system browser.
Future<void> launchAbout(BuildContext context) => launchStaticPage(
  context,
  sitePageUri('about'),
  "Couldn't open the About page.",
);

/// Opens the Help page in the system browser.
Future<void> launchHelpPage(BuildContext context) => launchStaticPage(
  context,
  sitePageUri('help'),
  "Couldn't open the Help page.",
);

/// "Terms · About · Help centre": the site's other pages, shown on the landing
/// and sign-in/sign-up screens beside the Privacy Policy link. Informational
/// links only; they carry no consent.
class SiteLinksRow extends StatelessWidget {
  const SiteLinksRow({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final baseStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colorScheme.onSurfaceVariant);
    final accentText = context.appColors.accentText;
    final linkStyle = baseStyle?.copyWith(
      color: accentText,
      fontWeight: AppTypeTokens.weightLabel,
      decoration: TextDecoration.underline,
      decorationColor: accentText,
    );
    Widget link(String label, Future<void> Function(BuildContext) open) =>
        Semantics(
          link: true,
          child: AppInkWell(
            link: true,
            focusOutset: AppFocusEdge.aroundText,
            onTap: () => open(context),
            borderRadius: BorderRadius.circular(AppRadius.tag),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: Text(label, style: linkStyle),
            ),
          ),
        );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        link('Terms', launchTerms),
        Text('·', style: baseStyle),
        link('About', launchAbout),
        Text('·', style: baseStyle),
        link('Help centre', launchHelpPage),
      ],
    );
  }
}

/// Opens [uri] in the system browser (shared by the Privacy Policy and the
/// community rules); a failure is a snackbar saying [failureMessage].
Future<void> launchStaticPage(
  BuildContext context,
  Uri uri,
  String failureMessage,
) async {
  final messenger = ScaffoldMessenger.of(context);
  var launched = false;
  try {
    launched = await launchUrl(
      uri,
      mode: LaunchMode.platformDefault,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    launched = false;
  }
  if (!launched) {
    messenger.showAppSnack(failureMessage);
  }
}

/// The tappable "Privacy Policy" link shown on sign-up, sign-in and Settings
/// — the one place that knows the URL and how to open it (one
/// widget, not a near-copy per screen).
///
/// With [leadingText] set (sign-up: the 13+/consent sentence), renders a full
/// line ending in the link. Without it (sign-in: just the link, "lighter"),
/// renders only the link itself.
class PrivacyPolicyLink extends StatelessWidget {
  const PrivacyPolicyLink({super.key, this.leadingText});

  /// Text shown before the link, e.g. "By signing up you confirm you're 13
  /// or older and agree to our ". Null (or empty) renders just the link.
  final String? leadingText;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final baseStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colorScheme.onSurfaceVariant);
    // Small accent text: the contrast-safe accent text colour, not the fill
    // accent (3:1 on white).
    final accentText = context.appColors.accentText;
    final linkStyle = baseStyle?.copyWith(
      color: accentText,
      fontWeight: AppTypeTokens.weightLabel,
      decoration: TextDecoration.underline,
      decorationColor: accentText,
    );
    final leading = leadingText;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (leading != null && leading.isNotEmpty)
          Text(leading, style: baseStyle, textAlign: TextAlign.center),
        Semantics(
          link: true,
          child: AppInkWell(
            link: true,
            focusOutset: AppFocusEdge.aroundText,
            onTap: () => launchPrivacyPolicy(context),
            borderRadius: BorderRadius.circular(AppRadius.tag),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: Text('Privacy Policy', style: linkStyle),
            ),
          ),
        ),
        if (leading != null && leading.isNotEmpty) Text('.', style: baseStyle),
      ],
    );
  }
}
