import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_mode_cubit.dart';
import '../../../../core/widgets/states/privacy_policy_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// Opens [showAuthHelp].
class AuthHelpButton extends StatelessWidget {
  const AuthHelpButton({super.key});

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: Icons.help_outline,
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
          "Location is optional. Dzeroth never reads your device's location; "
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

/// Light, Dark or System, before there is a Settings screen to reach.
class AuthAppearanceControl extends StatelessWidget {
  const AuthAppearanceControl({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ThemeModeCubit?>();
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<ThemeModeCubit, ThemeMode>(
      builder: (context, mode) => PopupMenuButton<ThemeMode>(
        tooltip: 'Appearance',
        initialValue: mode,
        onSelected: cubit.select,
        icon: Icon(switch (mode) {
          ThemeMode.light => Icons.light_mode_outlined,
          ThemeMode.dark => Icons.dark_mode_outlined,
          ThemeMode.system => Icons.brightness_auto_outlined,
        }, size: AppIconSize.md),
        itemBuilder: (_) => [
          for (final choice in [
            ThemeMode.light,
            ThemeMode.dark,
            ThemeMode.system,
          ])
            PopupMenuItem(
              value: choice,
              child: AppMenuItemRow(
                icon: switch (choice) {
                  ThemeMode.system => Icons.brightness_auto_outlined,
                  ThemeMode.light => Icons.light_mode_outlined,
                  ThemeMode.dark => Icons.dark_mode_outlined,
                },
                label: choice == ThemeMode.system
                    ? 'System'
                    : themeModeLabel(choice),
                selected: choice == mode,
              ),
            ),
        ],
      ),
    );
  }
}

/// What going on means, with the Terms and the Privacy Policy as links in the
/// sentence: "By continuing you agree to the Terms and Privacy Policy."
class EntryLegalLine extends StatefulWidget {
  const EntryLegalLine({super.key})
    : lead = 'By continuing you agree to the ',
      align = TextAlign.center;

  /// Creating an account also confirms the age, the only place the entry pages
  /// ask for it.
  const EntryLegalLine.signUp({super.key})
    : lead =
          "By creating an account you confirm you're 13 or older and agree to "
          'our ',
      align = TextAlign.start;

  final String lead;
  final TextAlign align;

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
          TextSpan(text: widget.lead),
          TextSpan(text: 'Terms', style: link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ],
      ),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
      textAlign: widget.align,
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
