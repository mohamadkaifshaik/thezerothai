import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/privacy_policy_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// Opens [showAuthHelp].
class AuthHelpButton extends StatelessWidget {
  const AuthHelpButton({super.key});

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: DzIcons.help,
    tooltip: 'Help',
    onPressed: () => showAuthHelp(context),
  );
}

/// How to get in, with the site's pages: help, about, terms and privacy.
void showAuthHelp(BuildContext context) => showAppDialog<void>(
  context: context,
  maxWidth: AppSize.alertDialogMax,
  builder: (context) => AppDialog(
    title: 'Getting in',
    body: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sign in or create an account with your email, or continue with an '
          'available provider. New email accounts need verification before you '
          'can continue.\n\n'
          "Location is optional. DZEROTH never reads your device's location; "
          'you can choose an area later in Settings.',
        ),
        SizedBox(height: AppSpacing.md),
        SiteLinksRow(),
      ],
    ),
    actions: [
      AppPillButton(
        label: 'Privacy Policy',
        variant: AppButtonVariant.outline,
        onPressed: () => launchPrivacyPolicy(context),
      ),
      AppPillButton(
        label: 'Got it',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  ),
);

/// What going on means, with the Terms and the Privacy Policy as links in the
/// sentence. On every page that can make an account: Google and Apple make one
/// from the sign-in page too.
class EntryLegalLine extends StatefulWidget {
  const EntryLegalLine({super.key});

  @override
  State<EntryLegalLine> createState() => _EntryLegalLineState();
}

class _EntryLegalLineState extends State<EntryLegalLine> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => launchTerms(context);
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => launchPrivacyPolicy(context);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = TextStyle(
      color: theme.colorScheme.onSurface,
      decoration: TextDecoration.underline,
    );
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: "By continuing you confirm you're 13 or older and agree to the ",
          ),
          TextSpan(text: 'Terms', style: link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ],
      ),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 19 / 13,
      ),
    );
  }
}

/// "or", between the email form and the providers.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        spacing: 12,
        children: [
          const Expanded(child: Divider(height: 1)),
          Text(
            'or',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    );
  }
}
