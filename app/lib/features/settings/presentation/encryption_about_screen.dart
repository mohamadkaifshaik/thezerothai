import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/device_sign_out_feature_flag.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../shared/widgets/primitives/display/app_tile_icon.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../messages/presentation/e2ee/encryption_copy.dart';
import '../../messages/presentation/e2ee/widgets/claim_headline.dart';
import 'settings_up.dart';

/// Settings > Encrypted messages > About (`/settings/encryption/about`, Plan 6
/// Task 4.A): "About encrypted messages", opened by the "What this covers"
/// link beside the claim headline.
///
/// While `claimVisible` holds it shows the §4.2 page (counsel draft, the
/// constants of `encryption_copy.dart`). The "If a device is lost or stolen"
/// section shows only with `device_sign_out` on as well (§5.3). Without it,
/// the lost-device item is an untitled line with the §5.3 fallback and
/// [kRemovalsNote], and the word "stolen" appears nowhere. Since 3d9168f5 the
/// server never sends `claim_live` without `device_sign_out`, so that case
/// remains only as a safeguard.
/// While the claim is not visible (a typed URL, iOS, a vault that cannot
/// open, the switch off) the page shows only the existing help lines
/// ([encryptionHelpLines]) and never the headline.
///
/// One layout at every width (the Settings leaf pattern): the readable column
/// of [ShellGeometry] on the phone, the tablet panes and the desktop shell.
class EncryptionAboutScreen extends StatelessWidget {
  const EncryptionAboutScreen({super.key, this.web = kIsWeb, this.platform});

  /// Web build: adds [kEncryptionHelpWeb] and [kWebStorageNote].
  final bool web;

  /// Platform word for the claim check; null reads the build's own.
  final String? platform;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppPageBar(
        title: kClaimAboutTitle,
        onBack: () => leaveSettingsLeaf(context, AppRouter.encryptionAboutPath),
      ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
            child: ClaimVisibilityBuilder(
              platform: platform,
              builder: (context, visible) => ListView(
                padding:
                    const EdgeInsets.all(AppSpacing.md) +
                    shellBottomInsets(context),
                children: visible
                    ? _claimPage(
                        context,
                        signOut: claimFlagsOf(context).features
                            .contains(kFeatureDeviceSignOut),
                      )
                    : [
                        const _Title(kEncryptionHowItWorksLabel),
                        const SizedBox(height: AppSpacing.sm),
                        for (final (i, line) in encryptionHelpLines(
                          web: web,
                        ).indexed)
                          _Fact(Icons.info_outline, body: line, first: i == 0),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _claimPage(BuildContext context, {required bool signOut}) {
    final theme = Theme.of(context);
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Semantics(
        header: true,
        child: Text(title, style: theme.textTheme.titleMedium),
      ),
    );
    return [
      // The page header. Its headline has no "What this covers" link: this
      // page IS what that link opens (fix round 1, code review m3).
      const _Title(kClaimHeadline),
      const SizedBox(height: AppSpacing.sm),
      Text(
        kClaimAboutLead,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: context.appColors.text2,
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      for (final item in kClaimCoversItems)
        _Fact(
          Icons.lock_outline,
          title: kClaimCoversHeader,
          body: item,
          first: true,
        ),
      section(kClaimNotCoveredHeader),
      for (final (i, item) in kClaimNotCoveredItems.indexed)
        _Fact(
          _icons[item.title] ?? Icons.info_outline,
          title: item.title,
          body: item.body,
          first: i == 0,
        ),
      // With device_sign_out off no stolen-device wording at all (§5.2,
      // fix round 1 B1): the §5.3 sentence and kRemovalsNote, untitled.
      if (signOut)
        const _Fact(
          Icons.phonelink_erase_outlined,
          title: kClaimLostDeviceItemTitle,
          body: kClaimLostDeviceItemBody,
        )
      else
        const _Fact(
          Icons.phonelink_erase_outlined,
          body: '$kClaimLostDeviceItemBodyNoSignOut $kRemovalsNote',
        ),
      for (final item in kClaimNotCoveredItemsAfter)
        _Fact(
          _icons[item.title] ?? Icons.info_outline,
          title: item.title,
          body: item.body,
        ),
      if (signOut) ...[
        section(kClaimLostDeviceHeader),
        const SizedBox(height: AppSpacing.sm),
        Text(kClaimLostDeviceBody, style: theme.textTheme.bodyMedium),
      ],
      if (web)
        for (final line in const [kEncryptionHelpWeb, kWebStorageNote])
          _Fact(Icons.language, body: line),
    ];
  }

  /// The picture of each fact, by its title.
  static const _icons = {
    'Who you message and when.': Icons.visibility_outlined,
    'Which post you share.': Icons.article_outlined,
    'Notifications.': Icons.notifications_outlined,
    'Reports.': Icons.flag_outlined,
    'The web.': Icons.language,
    'The iPhone and iPad app.': Icons.smartphone_outlined,
    'Your devices.': Icons.devices_other_outlined,
    "Checking who you're talking to.": Icons.verified_user_outlined,
    'Delivery.': Icons.send_outlined,
  };
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
  );
}

/// One fact: its picture, a [title] and what it means; a line over every one
/// but the [first].
class _Fact extends StatelessWidget {
  const _Fact(this.icon, {this.title, required this.body, this.first = false});

  final IconData icon;
  final String? title;
  final String body;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(top: BorderSide(color: context.appColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            AppTileIcon(icon: icon, size: 40),
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title case final title?)
                      Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      body,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
