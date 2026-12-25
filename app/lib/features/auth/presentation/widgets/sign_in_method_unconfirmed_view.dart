import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'sign_in_provider_mark.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/privacy_policy_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../settings/presentation/widgets/confirm_its_you.dart'
    show signInProviderLabel;
import '../../data/auth_repository.dart';
import '../bloc/auth_bloc.dart';
import '../request_sign_out.dart';
import 'entry_gate.dart';

/// Full-screen guidance shown when the server refuses this session with
/// `ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED` (after a device removal or removed
/// sign-in method, this session signed in with a method the account has not
/// confirmed).
///
/// It names the method that was used, once this session's token says so.
/// Nothing here can confirm it: a stolen session could then do the same.
/// Never auto-signs-out in a loop: the user reads the guidance and initiates
/// sign-out explicitly to switch to a confirmed sign-in method.
class SignInMethodUnconfirmedView extends StatefulWidget {
  const SignInMethodUnconfirmedView({super.key});

  @override
  State<SignInMethodUnconfirmedView> createState() =>
      _SignInMethodUnconfirmedViewState();
}

class _SignInMethodUnconfirmedViewState
    extends State<SignInMethodUnconfirmedView> {
  String? _provider;

  @override
  void initState() {
    super.initState();
    unawaited(_nameMethod());
  }

  Future<void> _nameMethod() async {
    final provider = await context
        .read<AuthRepository?>()
        ?.sessionSignInProvider();
    if (mounted && provider != null) setState(() => _provider = provider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = context.select((AuthBloc bloc) => bloc.state.user?.email);
    final provider = _provider;
    return EntryGate(
      icon: DzIcon(DzIcons.key, size: 32, color: context.appColors.accentText),
      title: 'Sign in the way you did before',
      message: SignInMethodUnconfirmedException.userMessage,
      actions: [
        AppPillButton(
          label: 'Sign out and switch',
          size: AppButtonSize.large,
          onPressed: () => unawaited(requestSignOut(context)),
        ),
        AppPillButton(
          label: 'Get help',
          variant: AppButtonVariant.text,
          onPressed: () => unawaited(launchHelpPage(context)),
        ),
      ],
      children: [
        if (provider != null)
          AppSurface(
            child: Row(
              spacing: 14,
              children: [
                SignInProviderMark(provider),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        signInProviderLabel(provider),
                        style: AppTextStyles.dzRowTitle(theme),
                      ),
                      Text(
                        [?email, 'not confirmed'].join(', '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
