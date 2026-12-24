import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format/coarse_wait.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/inputs/app_labeled_field.dart';
import '../../../shared/widgets/primitives/inputs/lower_case_text_formatter.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/domain/handle_rules.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../onboarding/presentation/widgets/handle_suggestion_chips.dart';
import '../../settings/presentation/settings_up.dart';
import 'bloc/change_handle_cubit.dart';
import 'profile_edit_error_messages.dart';
import 'widgets/profile_edit_unavailable.dart';

/// Settings -> Change handle (`/settings/handle`, only reachable with the
/// `profile_snapshot` flag on). Live availability check, a confirmation that
/// states the 7-day cooldown, then ChangeHandle; success lands on the
/// caller's profile under the new handle (the old one is free for others).
class ChangeHandleScreen extends StatelessWidget {
  const ChangeHandleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final handle = context.read<OnboardingBloc>().state.profile?.handle;
    if (handle == null) {
      // Router redirects keep profile-less callers out; belt and braces.
      return const ProfileEditUnavailable(title: 'Change handle');
    }
    return BlocProvider<ChangeHandleCubit>(
      create: (context) => ChangeHandleCubit(
        identityRepository: context.read<IdentityRepository>(),
        currentHandle: handle,
        onUnexpectedError: context.read<UnexpectedErrorReporter>(),
        suggestionsEnabled: context
            .read<OnboardingBloc>()
            .state
            .enabledFeatures
            .contains(kFeatureHandleSuggestions),
      ),
      child: _ChangeHandleView(
        currentHandle: handle,
      ),
    );
  }
}

class _ChangeHandleView extends StatefulWidget {
  const _ChangeHandleView({required this.currentHandle});

  final String currentHandle;

  @override
  State<_ChangeHandleView> createState() => _ChangeHandleViewState();
}

class _ChangeHandleViewState extends State<_ChangeHandleView> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirmAndSave(BuildContext context, String handle) async {
    final cubit = context.read<ChangeHandleCubit>();
    final confirmed = await showAppAlertConfirm(
      context,
      title: 'Change your handle to @$handle?',
      message:
          "You won't be able to change it again for 7 days. Links to your "
          'old handle stop working. Only you can take it back for 14 days, '
          'then it becomes available to other people.',
      confirmLabel: 'Change handle',
    );
    if (confirmed) await cubit.save();
  }

  void _leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      // Settings, or its Your account category on the tablet layout.
      context.go(settingsUpLocation(AppRouter.changeHandlePath));
    }
  }

  void _onState(BuildContext context, ChangeHandleState state) {
    final saved = state.saved;
    if (state.status == ChangeHandleStatus.saved && saved != null) {
      context.read<OnboardingBloc>().add(OnboardingProfileUpdated(saved));
      // The old /profile/<handle> URL may be stale now: land on the new one.
      context.go(AppRouter.profilePath(saved.handle));
      return;
    }
    final error = state.error;
    if (error == null) return;
    showAppSnack(context, changeHandleErrorMessage(error));
    if (error is FeatureDisabledException) {
      context.read<OnboardingBloc>().add(const OnboardingRefreshRequested());
    }
    context.read<ChangeHandleCubit>().errorShown();
  }

  static const EdgeInsets _inset = EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
  );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ChangeHandleCubit>();
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return BlocConsumer<ChangeHandleCubit, ChangeHandleState>(
      listener: _onState,
      builder: (context, state) {
        final cooldown = cubit.cooldownLeft;
        final onSave = state.canSave
            ? () => _confirmAndSave(context, state.handle)
            : null;
        final save = AppPillButton(
          label: onSave == null
              ? 'Change handle'
              : 'Change to @${state.handle}',
          size: phone ? AppButtonSize.large : AppButtonSize.regular,
          busy: state.isSaving,
          busySemanticsLabel: 'Saving',
          onPressed: onSave,
        );
        return PopScope(
          // A save in flight cannot be abandoned: leaving now would drop the
          // answer (and the profile update it carries) unseen.
          canPop: !state.isSaving,
          child: Scaffold(
            appBar: AppPageBar(
              title: 'Change handle',
              busy: state.isSaving,
              onBack: () => _leave(context),
            ),
            body: Column(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: SingleChildScrollView(
                        padding: EdgeInsets.only(
                          bottom:
                              AppSpacing.lg +
                              (phone
                                  ? 0
                                  : MediaQuery.paddingOf(context).bottom),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: _inset,
                              child: _field(cubit, state, cooldown, onSave),
                            ),
                            Padding(
                              padding: _inset,
                              child: HandleSuggestionChips(
                                handles:
                                    state.checkStatus ==
                                        HandleCheckStatus.unavailable
                                    ? state.suggestions
                                    : const [],
                                onChosen: (handle) {
                                  _controller.value = TextEditingValue(
                                    text: handle,
                                    selection: TextSelection.collapsed(
                                      offset: handle.length,
                                    ),
                                  );
                                  cubit.handleChanged(handle);
                                },
                              ),
                            ),
                            const SizedBox(height: 18),
                            SettingsGroup(
                              rows: [
                                _Swap(
                                  current: widget.currentHandle,
                                  next: state.canSave || state.isSaving
                                      ? state.handle
                                      : null,
                                ),
                              ],
                            ),
                            SettingsGroup(
                              rows: [
                                const SettingsRow(
                                  icon: Icons.schedule,
                                  title: 'You can change it again in 7 days',
                                ),
                                SettingsRow(
                                  icon: Icons.lock_outline,
                                  title:
                                      '@${widget.currentHandle} is kept for you '
                                      'for 14 days',
                                  subtitle:
                                      'After that, other people can take it',
                                ),
                                const SettingsRow(
                                  icon: Icons.link_off,
                                  title:
                                      'Links to your old handle stop working',
                                ),
                              ],
                            ),
                            if (!phone)
                              Padding(
                                padding: _inset,
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: AppSpacing.sm,
                                  children: [
                                    save,
                                    AppPillButton(
                                      label: 'Cancel',
                                      variant: AppButtonVariant.outline,
                                      onPressed: state.isSaving
                                          ? null
                                          : () => _leave(context),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (phone) ...[
                  Divider(height: 1, color: context.appColors.hairline),
                  SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: SizedBox(width: double.infinity, child: save),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _field(
    ChangeHandleCubit cubit,
    ChangeHandleState state,
    Duration? cooldown,
    VoidCallback? onSave,
  ) {
    final said = state.checkMessage;
    // The lockout is the only thing to say while it lasts.
    final check = cooldown == null ? state.checkStatus : HandleCheckStatus.idle;
    final available = check == HandleCheckStatus.available;
    // Half a handle is not a mistake yet: the rule stays a hint.
    final refused =
        check == HandleCheckStatus.unavailable && said != kHandleFormatMessage;
    return AppLabeledField(
      label: 'New handle',
      controller: _controller,
      enabled: !state.isSaving,
      prefixText: '@',
      // A handle is not prose.
      plainText: true,
      textInputAction: TextInputAction.done,
      inputFormatters: [
        const LowerCaseTextFormatter(),
        FilteringTextInputFormatter.deny(RegExp('^@')),
        LengthLimitingTextInputFormatter(kMaxHandleLength),
      ],
      limit: kMaxHandleLength,
      remaining: kMaxHandleLength - _controller.text.length,
      error: cooldown != null
          ? 'You can change your handle again in ${coarseWait(cooldown)}.'
          : refused
          ? said
          : null,
      helper: switch (check) {
        HandleCheckStatus.checking => 'Checking availability…',
        HandleCheckStatus.available => 'Handle is available',
        HandleCheckStatus.unknown => said,
        _ => kHandleFormatHint,
      },
      helperColor: available ? context.appColors.accentText : null,
      suffixIcon: switch (check) {
        HandleCheckStatus.checking => const ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: AppSpinner(size: AppIconSize.sm),
          ),
        ),
        HandleCheckStatus.available => Icon(
          Icons.check,
          color: context.appColors.accentText,
        ),
        _ => null,
      },
      onChanged: cubit.handleChanged,
      onSubmitted: (_) => onSave?.call(),
    );
  }
}

/// The person with the old handle and the one it becomes, as others will see
/// them.
class _Swap extends StatelessWidget {
  const _Swap({required this.current, required this.next});

  final String current;

  /// Null while there is none that can be taken.
  final String? next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final next = this.next;
    final profile = context.select((OnboardingBloc bloc) => bloc.state.profile);
    final name = profile == null || profile.displayName.isEmpty
        ? '@$current'
        : profile.displayName;
    return Semantics(
      container: true,
      label: next == null
          ? '$name, @$current'
          : '$name, @$current becomes @$next',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          spacing: 14,
          children: [
            AppAvatar(
              url: profile?.avatarThumbUrl ?? '',
              name: name,
              radius: 24,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleSmall),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      Text(
                        '@$current',
                        style: next == null
                            ? muted
                            : muted?.copyWith(
                                decoration: TextDecoration.lineThrough,
                              ),
                      ),
                      if (next != null)
                        Text(
                          '@$next',
                          style: muted?.copyWith(
                            color: context.appColors.accentText,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
