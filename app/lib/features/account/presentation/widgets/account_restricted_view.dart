import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../auth/presentation/request_sign_out.dart';
import '../../../auth/presentation/widgets/entry_gate.dart';
import '../../../moderation/data/moderation_repository.dart';
import '../../../moderation/domain/community_rules.dart';
import '../../../moderation/domain/enforcement_copy.dart';
import '../../../moderation/presentation/account_status_screen.dart';
import '../../../moderation/presentation/bloc/account_status_cubit.dart';
import '../data_export_screen.dart';
import '../delete_account_screen.dart';

/// Shown under the restriction: someone who just deleted their account and
/// signed in again sees this view until the erasure finishes.
const kAccountDeletionInProgressNote =
    'If you asked to delete this account, its data is being erased now. '
    "That can take a little while, and there's nothing more you need to do.";

/// Full-screen state for the signed-in account being suspended (or pending
/// deletion): every RPC but DeleteAccount, the caller's own moderation
/// decisions (GetMyEnforcements, SubmitAppeal) and, while suspended, the export
/// of their data answers ACCOUNT_RESTRICTED, so the app has nothing else to
/// show.
///
/// It names the decision in force, read once, and leads to it and its appeal
/// (Account status, opened over this view: its route would show this view
/// again). The server does not say that a deletion is why, so the note about
/// one shows once the decisions are read and none closes the account. It never names a reporter or
/// a moderator, and other people's suspended or hidden content keeps the
/// ordinary "not available" wording elsewhere.
class AccountRestrictedView extends StatefulWidget {
  const AccountRestrictedView({super.key});

  @override
  State<AccountRestrictedView> createState() => _AccountRestrictedViewState();
}

class _AccountRestrictedViewState extends State<AccountRestrictedView> {
  AccountStatusCubit? _status;

  @override
  void initState() {
    super.initState();
    final repository = context.read<ModerationRepository?>();
    if (repository != null) {
      _status = AccountStatusCubit(repository: repository);
      unawaited(_status!.load());
    }
  }

  @override
  void dispose() {
    unawaited(_status?.close());
    super.dispose();
  }

  Future<void> _openDecision() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AccountStatusScreen()),
    );
    if (mounted) unawaited(_status?.load());
  }

  void _openExport() => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const DataExportScreen(suspended: true),
      ),
    ),
  );

  void _openDelete() => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const DeleteAccountScreen(suspended: true),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) return _page(context, null);
    return BlocBuilder<AccountStatusCubit, AccountStatusState>(
      bloc: status,
      builder: (context, state) => _page(
        context,
        state.enforcements.where(closesAccount).firstOrNull,
        loading: state.loading,
        failed: state.error != null,
      ),
    );
  }

  Widget _page(
    BuildContext context,
    pb.Enforcement? decision, {
    bool loading = false,
    bool failed = false,
  }) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return EntryGate(
      tint: colors.warningTint,
      icon: DzIcon(DzIcons.warning, size: 32, color: colors.warning),
      title: 'This account is restricted',
      message: "You can't use DZEROTH with this account right now.",
      actions: [
        AppPillButton(
          key: const ValueKey('restricted-account-status'),
          label: 'See the decision and appeal',
          size: AppButtonSize.large,
          onPressed: () => unawaited(_openDecision()),
        ),
        // Not while the account may be being deleted: its data is going.
        if (decision != null) ...[
          AppPillButton(
            label: 'Download my data',
            variant: AppButtonVariant.outline,
            size: AppButtonSize.large,
            onPressed: _openExport,
          ),
          AppPillButton(
            label: 'Delete my account',
            variant: AppButtonVariant.outline,
            size: AppButtonSize.large,
            onPressed: _openDelete,
          ),
        ],
        AppPillButton(
          label: 'Sign out',
          variant: AppButtonVariant.text,
          onPressed: () => unawaited(requestSignOut(context)),
        ),
      ],
      children: [
        if (decision != null)
          _Decision(decision)
        else if (loading)
          const AppSpinner()
        else if (failed) ...[
          Text(
            "Couldn't load the reason. Check your connection and try again.",
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          AppPillButton(
            label: 'Try again',
            variant: AppButtonVariant.outline,
            onPressed: () => unawaited(_status?.load()),
          ),
        ] else
          Text(
            kAccountDeletionInProgressNote,
            key: const ValueKey('restricted-deletion-note'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// The decision in force: what it is, why and until when.
class _Decision extends StatelessWidget {
  const _Decision(this.decision);

  final pb.Enforcement decision;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final end = enforcementEnd(decision);
    return SizedBox(
      width: double.infinity,
      child: AppSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              enforcementTitle(decision.kind),
              style: theme.textTheme.titleSmall,
            ),
            Text(
              [
                if (decision.ruleCode.isNotEmpty)
                  'Rule: ${ruleCodeLabel(decision.ruleCode)}.',
                if (end != null) 'Active until ${formatScheduledTime(end)}',
                if (end == null) 'Active until it is lifted',
              ].join(' '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
