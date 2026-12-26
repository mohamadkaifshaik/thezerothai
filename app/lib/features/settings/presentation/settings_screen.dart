import 'dart:async';

import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/layout/app_form_column.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../location/domain/location_copy.dart';
import '../../location/domain/location_feature_flag.dart';
import '../../location/domain/location_models.dart';
import '../../location/presentation/bloc/location_settings_cubit.dart';
import '../../location/presentation/widgets/location_settings_scope.dart';
import '../../moderation/presentation/account_status_screen.dart'
    show kAccountStatusSubtitle, kAccountStatusTitle;
import '../../moderation/presentation/console/console_copy.dart'
    show kModerationConsoleTitle;
import '../../moderation/presentation/console/console_cubits.dart';
import '../../moderation/presentation/console/staff_role_scope.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart'
    show StaffRole;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/feature_flags/sign_in_methods_feature_flag.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/shell_entries.dart';
import '../../../core/telemetry/telemetry_consent_copy.dart';
import '../../../core/telemetry/telemetry_consent_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/text_size_cubit.dart';
import '../../../core/theme/theme_mode_cubit.dart';
import '../../../core/widgets/states/privacy_policy_link.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/widgets/states/telemetry_consent_card.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/display/app_tile_icon.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../account/presentation/account_feature_flags.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../auth/presentation/request_sign_out.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../messages/domain/e2ee/device/encryption_access.dart';
import '../../messages/domain/messaging_feature_gate.dart';
import '../../messages/presentation/e2ee/encryption_access_builder.dart';
import '../../messages/domain/messaging_feature_flag.dart' show kFeatureE2eeDm;
import '../../messages/presentation/e2ee/encryption_copy.dart';
import '../../messages/presentation/e2ee/encryption_status.dart';
import '../../messages/presentation/e2ee/encryption_status_card.dart';
import '../../messages/presentation/widgets/messaging_access_builder.dart';
import '../../notifications/presentation/notification_settings_screen.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../posts/presentation/drafts/unsent_posts_cubit.dart';
import '../../premium/domain/subscription_models.dart';
import '../../premium/presentation/bloc/subscription_cubit.dart';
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
import 'sign_in_methods_screen.dart' show kSignInMethodsTitle;
import 'widgets/message_privacy_rows.dart';
import 'widgets/protect_posts_row.dart';
import 'widgets/settings_choice_row.dart';
import 'widgets/sign_in_methods_review_banner.dart';
import 'widgets/telemetry_consent_row.dart';
import 'widgets/unsent_posts_row.dart';

part 'settings_categories_pane.dart';
part 'settings_rows_builder.dart';

/// Settings: five categories, the same at every size, each with its own page
/// ([categoryId], the `c` query parameter of `/settings`):
/// - on phones and narrow tablets this route is the list of categories, and a
///   category's page is pushed over it;
/// - from [AppBreakpoints.expanded] up the shell shows the list
///   ([SettingsCategoriesPane]) and this route is the page beside it, a
///   placeholder while no category is chosen (Your account on the desktop,
///   [SettingsDesktopDetail]).
///
/// An unknown `c`, or a category with no visible rows, is the same as none.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.categoryId});

  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    final geometry = ShellGeometry.maybeOf(context);
    return _SettingsPage(
      category: settingsCategoryFromId(categoryId),
      split:
          geometry != null &&
          geometry.tablet &&
          geometry.band == ShellBand.expanded,
    );
  }
}
