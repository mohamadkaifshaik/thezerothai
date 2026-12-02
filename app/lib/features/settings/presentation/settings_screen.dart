import 'dart:async';

import '../../location/domain/location_copy.dart';
import '../../location/domain/location_feature_flag.dart';
import '../../location/domain/location_models.dart';
import '../../location/presentation/bloc/location_settings_cubit.dart';
import '../../location/presentation/widgets/location_settings_scope.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/feature_flags/sign_in_methods_feature_flag.dart';
import '../../../core/feature_flags/ui_shell_feature_flag.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/shell_entries.dart';
import '../../../core/telemetry/telemetry_consent_copy.dart';
import '../../../core/telemetry/telemetry_consent_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/text_size_cubit.dart';
import '../../../core/theme/theme_mode_cubit.dart';
import '../../../core/widgets/privacy_policy_link.dart';
import '../../../core/widgets/shell_geometry.dart';
import '../../../core/widgets/telemetry_consent_card.dart';
import '../../../shared/widgets/primitives/settings_group.dart';
import '../../../shared/widgets/primitives/settings_phone_style.dart';
import '../../account/presentation/account_feature_flags.dart';
import '../../messages/domain/messaging_feature_flag.dart'
    show kFeatureMessaging;
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../auth/presentation/request_sign_out.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../messages/domain/e2ee/encrypted_messaging.dart';
import '../../messages/domain/e2ee/encryption_access.dart';
import '../../messages/domain/messaging_feature_gate.dart';
import '../../messages/presentation/e2ee/encryption_access_builder.dart';
import '../../messages/presentation/e2ee/encryption_copy.dart';
import '../../messages/presentation/e2ee/encryption_status.dart';
import '../../messages/presentation/e2ee/encryption_status_card.dart';
import '../../messages/presentation/widgets/messaging_access_builder.dart';
import '../../notifications/presentation/notification_settings_messages.dart';
import '../../notifications/presentation/notification_settings_screen.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../posts/presentation/bloc/unsent_posts_cubit.dart';
import '../../profile/domain/profile_edit_feature_flag.dart';
import '../domain/private_accounts_feature_flag.dart';
import '../domain/message_privacy.dart';
import '../domain/settings_categories.dart';
import 'bloc/data_usage_cubit.dart';
import 'bloc/undo_send_cubit.dart';
import 'undo_send_messages.dart';
import 'bloc/message_privacy_cubit.dart';
import 'data_usage_messages.dart';
import 'bloc/protect_posts_cubit.dart';
import 'message_settings_messages.dart';
import 'protect_posts_messages.dart';
import 'settings_up.dart';
import 'sign_in_methods_screen.dart' show kSignInMethodsTitle;
import 'widgets/message_privacy_rows.dart';
import 'widgets/protect_posts_row.dart';
import 'widgets/scheduled_posts_row.dart';
import 'widgets/settings_choice_row.dart';
import 'widgets/sign_in_methods_review_banner.dart';
import 'widgets/telemetry_consent_row.dart';
import 'widgets/unsent_posts_row.dart';

part 'settings_categories_pane.dart';
part 'settings_rows_builder.dart';

/// Phase 0 settings: account info + sign out. Notification, privacy and
/// data-export settings (RequestAccountExport, DeleteAccount) land with the
/// account-settings feature. "Blocked accounts"/"Muted accounts" (graph
/// plan) only appear when the graph feature flag is on —
/// "Protect your posts" shows with `private_accounts` on,
/// and for an already protected account whatever the flag (the undo rule).
///
/// The rows are grouped into sections; a section whose rows are all gated
/// off is not shown at all.
///
/// On the tablet layout (`ui_shell` + `ui_tablet`, 600-1199dp; tablet plan
/// section 4.3) the same rows are sorted into [SettingsCategory]s instead,
/// and [categoryId] (the `c` query parameter) is the open one:
/// - band A (600-839): no category = the categories list; a category = its
///   page, pushed over the list;
/// - band B (840-1199): this route is the detail beside the shell's
///   [SettingsCategoriesPane]: no category = the placeholder; a category =
///   its page.
/// An unknown `c`, or a category with no visible rows, is the same as none.
/// Phones, desktop and the legacy layout ignore [categoryId].
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.categoryId});

  /// The `c` query parameter of `/settings` (tablet layout only).
  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    // Published by the tablet shell only, so every other layout keeps the
    // page below exactly as before.
    final geometry = ShellGeometry.maybeOf(context);
    if (geometry != null && geometry.tablet) {
      return _SettingsTabletPage(
        category: settingsCategoryFromId(categoryId),
        split: geometry.band == ShellBand.expanded,
      );
    }
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Scaffold(
      backgroundColor: SettingsPhoneStyle.background(context),
      appBar: phone
          ? _phoneHeader(context)
          : AppBar(title: const Text('Settings')),
      // The same ~600 dp column as the Home feed on wide screens.
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.mobile),
          child: const SettingsList(),
        ),
      ),
    );
  }

  PreferredSizeWidget _phoneHeader(BuildContext context) {
    final background = SettingsPhoneStyle.background(context);
    final ink = SettingsPhoneStyle.ink(context);
    final router = GoRouter.maybeOf(context);
    final routeCanPop = ModalRoute.of(context)?.canPop ?? false;
    final textScaler = MediaQuery.textScalerOf(context);
    return AppBar(
      // The artboard's 60px content box has 8px padding and a 1px rule.
      toolbarHeight:
          77 + (textScaler.scale(24) - 24).clamp(0.0, double.infinity),
      automaticallyImplyLeading: false,
      backgroundColor: background,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      leadingWidth: 52,
      titleSpacing: 6,
      shape: Border(
        bottom: BorderSide(
          color: SettingsPhoneStyle.isDark(context)
              ? Theme.of(context).colorScheme.outlineVariant
              : AppPalette.lightContainerHighest,
        ),
      ),
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: Center(
          child: IconButton(
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: DzIcon(
              Directionality.of(context) == TextDirection.rtl
                  ? DzIcons.chevronRight
                  : DzIcons.back,
              size: 22,
              strokeWidth: 2,
              color: ink,
            ),
            onPressed: routeCanPop || router != null
                ? () {
                    if (routeCanPop) {
                      Navigator.of(context).maybePop();
                      return;
                    }
                    final handle = context
                        .read<OnboardingBloc?>()
                        ?.state
                        .profile
                        ?.handle;
                    router!.go(
                      handle == null || handle.isEmpty
                          ? AppRouter.homePath
                          : AppRouter.profilePath(handle),
                    );
                  }
                : null,
          ),
        ),
      ),
      title: const Text(
        'Settings',
        style: TextStyle(
          fontFamily: AppFonts.heading,
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// The grouped Settings rows. On phones and tablets a row pushes its page; in
/// the master-detail layout ([AppBreakpoints.tablet] and up, where the shell
/// shows this list beside the page) it replaces the detail pane instead, and
/// the row of the open page ([selectedPath]) is highlighted. (The tablet
/// layout, `ui_tablet`, sorts the same rows into categories instead; see
/// [SettingsScreen].)
class SettingsList extends StatelessWidget {
  const SettingsList({super.key, this.selectedPath});

  final String? selectedPath;

  @override
  Widget build(BuildContext context) {
    return _SettingsRowsScope(builder: _buildList);
  }

  Widget _buildList(
    BuildContext context, {
    required bool showProtect,
    required MessagingAccess messaging,
  }) {
    final masterDetail =
        MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;
    void open(String path) =>
        masterDetail ? context.go(path) : context.push(path);
    bool selected(String path) => masterDetail && selectedPath == path;

    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final rows = _rowsFor(
      context,
      showProtect: showProtect,
      messaging: messaging,
      open: open,
      selected: selected,
      phone: phone,
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        (phone ? 24 : AppSpacing.lg) + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (rows.signInMethodsReviewBanner != null)
          rows.signInMethodsReviewBanner!,
        for (final (title, rows) in rows.landingGroups(phone: phone))
          if (rows.isNotEmpty)
            SettingsGroup(
              title: title,
              rows: rows,
              style: SettingsGroupStyle.phone,
            ),
        if (phone) _SettingsPhoneFooter(onLogout: rows.signOut.onTap!),
      ],
    );
  }
}

class _SettingsPhoneFooter extends StatefulWidget {
  const _SettingsPhoneFooter({required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<_SettingsPhoneFooter> createState() => _SettingsPhoneFooterState();
}

class _SettingsPhoneFooterState extends State<_SettingsPhoneFooter> {
  late final _package = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = SettingsPhoneStyle.isDark(context);
    final ink = dark ? theme.colorScheme.error : AppPalette.settingsSignOutInk;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton(
            onPressed: widget.onLogout,
            style: OutlinedButton.styleFrom(
              backgroundColor: SettingsPhoneStyle.card(context),
              foregroundColor: ink,
              minimumSize: const Size(0, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const RoundedRectangleBorder(
                borderRadius: SettingsPhoneStyle.radius,
              ),
              side: BorderSide(
                color: dark ? ink : AppPalette.settingsSignOutBorder,
              ),
              textStyle: SettingsPhoneStyle.title(context),
            ),
            child: const Text('Log out'),
          ),
          const SizedBox(height: 12),
          FutureBuilder<PackageInfo>(
            future: _package,
            builder: (context, snapshot) {
              final version = snapshot.data?.version;
              return Text(
                version == null || version.isEmpty
                    ? 'dzeroth'
                    : 'dzeroth · version $version',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12,
                  color: SettingsPhoneStyle.muted(context),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
