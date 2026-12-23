import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// "Delete account" action for callers who have no profile yet or have not
/// verified their email (L-5). Those callers cannot reach Settings, and the
/// server cannot delete them, so the delete page removes the Firebase Auth user
/// from the device. Shown without the `account_lifecycle` flag check because
/// `GetMe` (the flag source) is not available to these callers; store rules
/// (5.1.1(v)) require the action to exist.
class DeleteAccountLink extends StatelessWidget {
  const DeleteAccountLink({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPillButton(
      label: 'Delete account',
      variant: AppButtonVariant.dangerText,
      onPressed: () => context.push(AppRouter.onboardingDeletePath),
    );
  }
}
