import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/states/privacy_policy_link.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/app_status_card.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../../settings/presentation/settings_up.dart';
import '../data/moderation_repository.dart';
import '../domain/community_rules.dart';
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
      context.go(settingsUpLocation(AppRouter.accountStatusPath));
    }
  }

  Future<void> _appeal(pb.Enforcement e) async {
    final updated = await showAppealSheet(context, e);
    if (updated == null || !mounted) return;
    _cubit.replaced(updated);
    showAppSnack(context, 'Appeal sent');
  }

  Future<void> _openPast(pb.Enforcement e) async {
    final appeal = await showAppSheet<bool>(
      context: context,
      semanticLabel: enforcementHeadline(e),
      tabletDialogMaxWidth: AppSize.sheetDialog,
      builder: (context) => _PastDecision(e),
    );
    if (appeal == true && mounted) await _appeal(e);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppPageBar(title: kAccountStatusTitle, onBack: _back),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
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
                final settled = !state.loading && state.error == null;
                return RefreshIndicator(
                  onRefresh: _cubit.load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      top: AppSpacing.md,
                      bottom: MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      _inset(_Standing(state.active.toList())),
                      if (state.error != null)
                        _inset(
                          AppNote(
                            "Couldn't refresh this page. It may be out of "
                            'date.',
                            tone: AppNoteTone.warning,
                            action: AppPillButton(
                              label: 'Try again',
                              variant: AppButtonVariant.outline,
                              compact: true,
                              onPressed: _cubit.load,
                            ),
                          ),
                        ),
                      if (state.active.isNotEmpty) ...[
                        _inset(
                          const SettingsGroupTitle('Active now'),
                          after: 0,
                        ),
                        for (final e in state.active)
                          _inset(
                            AppSurface(
                              key: ValueKey('enforcement-${e.enforcementId}'),
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: _Story(
                                e,
                                onAppeal: settled && canAppeal(e)
                                    ? () => _appeal(e)
                                    : null,
                              ),
                            ),
                            after: 12,
                          ),
                        const SizedBox(height: 6),
                      ],
                      if (state.past.isNotEmpty)
                        SettingsGroup(
                          title: 'Past decisions',
                          rows: [
                            for (final e in state.past)
                              SettingsRow(
                                key: ValueKey('enforcement-${e.enforcementId}'),
                                icon:
                                    e.appealState ==
                                        pb.AppealState.APPEAL_STATE_OVERTURNED
                                    ? Icons.check
                                    : Icons.info_outline,
                                title: enforcementHeadline(e),
                                subtitle: pastEnforcementLine(
                                  e,
                                  (at) => formatDayNear(at, widget.now()),
                                ),
                                onTap: settled ? () => _openPast(e) : null,
                              ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _inset(Widget child, {double after = 18}) => Padding(
    padding: EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, after),
    child: child,
  );
}

/// Good or limited, in one line.
class _Standing extends StatelessWidget {
  const _Standing(this.active);

  final List<pb.Enforcement> active;

  @override
  Widget build(BuildContext context) {
    if (active.isEmpty) {
      return const AppStatusCard(
        icon: Icons.check,
        title: 'Your account is in good standing',
        message: 'Nothing on it is limited.',
      );
    }
    final closed = active.where(closesAccount).firstOrNull;
    if (closed != null) {
      return AppStatusCard(
        icon: Icons.warning_amber,
        tone: AppNoteTone.warning,
        title: enforcementHeadline(closed),
        message: 'You can read this page, appeal, or delete your account.',
      );
    }
    return AppStatusCard(
      icon: Icons.warning_amber,
      tone: AppNoteTone.warning,
      title: active.length == 1
          ? 'One feature is limited'
          : '${active.length} features are limited',
      message: 'Everything else on your account works.',
    );
  }
}

/// A decision as a small story: what, why, until when, and whether it can
/// still be appealed.
class _Story extends StatelessWidget {
  const _Story(this.e, {required this.onAppeal});

  final pb.Enforcement e;
  final VoidCallback? onAppeal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final end = enforcementEnd(e);
    final title = Text(
      enforcementHeadline(e),
      style: theme.textTheme.titleMedium,
    );
    final until = AppTintBadge(
      label: end == null ? 'Active' : 'Until ${formatDay(end)}',
      tone: AppTintTone.warning,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // At large text the title needs the whole width.
        if (MediaQuery.textScalerOf(context).scale(1) >= 1.3) ...[
          title,
          const SizedBox(height: 6),
          Align(alignment: AlignmentDirectional.centerStart, child: until),
        ] else
          Row(
            spacing: 10,
            children: [
              Expanded(child: title),
              until,
            ],
          ),
        ..._decisionBody(context, e),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: AppSpacing.sm,
          children: [
            if (onAppeal != null)
              AppPillButton(
                label: 'Appeal',
                variant: AppButtonVariant.navy,
                compact: true,
                onPressed: onAppeal,
              ),
            _rule(context),
          ],
        ),
      ],
    );
  }
}

/// Why (the moderator's words, else what the decision does while it holds), the
/// rule and the day, and how an appeal stands.
List<Widget> _decisionBody(BuildContext context, pb.Enforcement e) {
  final theme = Theme.of(context);
  final muted = theme.textTheme.bodySmall?.copyWith(
    color: theme.colorScheme.onSurfaceVariant,
  );
  final line = [
    if (e.ruleCode.isNotEmpty) 'Rule: ${ruleCodeLabel(e.ruleCode)}.',
    if (e.hasCreatedAt()) 'Decided ${formatDay(e.createdAt.toDateTime())}',
  ].join(' ');
  final appeal = appealStateLabel(e.appealState);
  final holds = e.active || e.kind == pb.EnforcementKind.ENFORCEMENT_KIND_WARN;
  final why = e.message.isNotEmpty
      ? e.message
      : holds
      ? enforcementEffect(e.kind)
      : '';
  return [
    if (why.isNotEmpty) ...[
      const SizedBox(height: 6),
      Text(why, style: theme.textTheme.bodyMedium),
    ],
    if (line.isNotEmpty) ...[
      const SizedBox(height: 6),
      Text(line, style: muted),
    ],
    if (appeal != null) ...[
      const SizedBox(height: 6),
      Text(
        appeal,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  ];
}

AppPillButton _rule(BuildContext context) => AppPillButton(
  label: 'Read the rule',
  variant: AppButtonVariant.outline,
  compact: true,
  onPressed: () => unawaited(launchCommunityRules(context, fromTheTop: true)),
);

/// A past decision opened from its row. Answers true to go on to the appeal.
class _PastDecision extends StatelessWidget {
  const _PastDecision(this.e);

  final pb.Enforcement e;

  @override
  Widget build(BuildContext context) {
    final appeal = canAppeal(e);
    return AppSheetForm(
      title: enforcementHeadline(e),
      cancel: false,
      secondary: appeal
          ? AppPillButton(
              label: 'Close',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.large,
              onPressed: () => Navigator.of(context).pop(false),
            )
          : null,
      action: appeal
          ? AppPillButton(
              label: 'Appeal',
              size: AppButtonSize.large,
              onPressed: () => Navigator.of(context).pop(true),
            )
          : AppPillButton(
              label: 'Close',
              variant: AppButtonVariant.outline,
              size: AppButtonSize.large,
              onPressed: () => Navigator.of(context).pop(false),
            ),
      children: [
        ..._decisionBody(context, e),
        const SizedBox(height: 14),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _rule(context),
        ),
      ],
    );
  }
}
