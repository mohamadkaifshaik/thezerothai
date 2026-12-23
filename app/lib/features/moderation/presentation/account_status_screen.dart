import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../shared/format/scheduled_time.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../settings/presentation/settings_up.dart';
import '../data/moderation_repository.dart';
import '../domain/enforcement_copy.dart';
import 'appeal_sheet.dart';
import 'bloc/account_status_cubit.dart';

/// Title of the Account status page and its Settings row.
const kAccountStatusTitle = 'Account status';

/// The Settings row's subtitle.
const kAccountStatusSubtitle = 'Warnings, restrictions and appeals';

/// Settings -> Account status (`/settings/account-status`): the moderation
/// decisions on the caller's account, what each one does and until when, and
/// the one appeal each allows. Reachable by a suspended account (the server
/// lets GetMyEnforcements and SubmitAppeal through), never behind a flag.
class AccountStatusScreen extends StatefulWidget {
  const AccountStatusScreen({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  State<AccountStatusScreen> createState() => _AccountStatusScreenState();
}

class _AccountStatusScreenState extends State<AccountStatusScreen> {
  late final AccountStatusCubit _cubit = AccountStatusCubit(
    repository: context.read<ModerationRepository>(),
  )..load();

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  void _back() {
    // Navigator, not the router: the restricted-account view opens this page
    // as a plain route over itself.
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      context.go(
        settingsLeafExitLocation(context, AppRouter.accountStatusPath),
      );
    }
  }

  Future<void> _appeal(pb.Enforcement e) async {
    final updated = await showAppealSheet(context, e);
    if (updated == null || !mounted) return;
    _cubit.replaced(updated);
    showAppSnack(context, 'Appeal sent');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(
                title: kAccountStatusTitle,
                onBack: _back,
                leading: settingsUpButton(
                  context,
                  settingsUpLocation(AppRouter.accountStatusPath),
                ),
              ),
              Expanded(
                child: BlocBuilder<AccountStatusCubit, AccountStatusState>(
                  bloc: _cubit,
                  builder: (context, state) {
                    if (state.loading && state.enforcements.isEmpty) {
                      return const AppLoadingView(
                        label: 'Loading your account status',
                      );
                    }
                    if (state.error != null && state.enforcements.isEmpty) {
                      return AppErrorView(
                        error: state.error!,
                        onRetry: _cubit.load,
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: _cubit.load,
                      child: ListView(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        children: [
                          _Summary(active: state.hasActive),
                          if (state.error != null)
                            TextButton(
                              onPressed: _cubit.load,
                              child: const Text('Retry account status'),
                            ),
                          for (final e in state.enforcements)
                            _EnforcementCard(
                              key: ValueKey('enforcement-${e.enforcementId}'),
                              enforcement: e,
                              now: widget.now(),
                              onAppeal:
                                  !state.loading &&
                                      state.error == null &&
                                      canAppeal(e)
                                  ? () => _appeal(e)
                                  : null,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            active ? Icons.gpp_maybe_outlined : Icons.verified_user_outlined,
            color: active ? colors.warning : colors.positive,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              active
                  ? 'Some features are limited on your account. Each '
                        'decision below says what and until when.'
                  : 'Your account is in good standing. Past decisions stay '
                        'listed here for a while.',
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}

class _EnforcementCard extends StatelessWidget {
  const _EnforcementCard({
    super.key,
    required this.enforcement,
    required this.now,
    required this.onAppeal,
  });

  final pb.Enforcement enforcement;
  final DateTime now;
  final VoidCallback? onAppeal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final e = enforcement;
    final end = enforcementEnd(e);
    final appeal = appealStateLabel(e.appealState);
    final status = e.active
        ? (end == null ? 'Active' : 'Active until ${formatScheduledTime(end)}')
        : 'Ended';
    return AppSurface(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  enforcementTitle(e.kind),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              _StatusPill(label: e.active ? 'Active' : 'Ended', on: e.active),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(enforcementEffect(e.kind), style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.xs),
          if (e.ruleCode.isNotEmpty)
            Text('Rule: ${ruleCodeLabel(e.ruleCode)}', style: muted),
          if (e.hasCreatedAt())
            Text(
              'Decided ${formatScheduledDate(e.createdAt.toDateTime())}',
              style: muted,
            ),
          Text(status, style: muted),
          if (appeal != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(appeal, style: theme.textTheme.bodyMedium),
          ],
          if (onAppeal != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppPillButton(
                label: 'Appeal',
                variant: AppButtonVariant.outline,
                compact: true,
                onPressed: onAppeal,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.on});

  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final color = on ? colors.warning : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs / 2,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}
