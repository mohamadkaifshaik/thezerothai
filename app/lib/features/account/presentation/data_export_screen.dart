import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../app/session_wiring.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/format/scheduled_time.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/inputs/app_form_page.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/layout/app_status_card.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../settings/presentation/settings_up.dart';
import '../data/account_repository.dart';
import 'account_feature_flags.dart';
import 'bloc/account_cubit.dart';
import 'bloc/data_export_cubit.dart';
import 'widgets/password_prompt_dialog.dart';

/// Settings -> Export data (`/settings/export`, only reachable with the
/// account-lifecycle flag on; see `AppRouter`). Request, bounded polling,
/// then open the signed link with `url_launcher` (never logged). A pending
/// export survives leaving the screen (saved id, see `AppDatabase`).
/// `AccountRestrictedView` opens it too, whatever the flags.
class DataExportScreen extends StatefulWidget {
  const DataExportScreen({super.key, this.suspended = false});

  /// Opened over the restricted-account view. The app reads no flags for a
  /// suspended account, so it asks for a ZIP and takes what the server makes.
  final bool suspended;

  @override
  State<DataExportScreen> createState() => _DataExportScreenState();
}

class _DataExportScreenState extends State<DataExportScreen> {
  late final AccountCubit _account = AccountCubit(
    accountRepository: context.read<AccountRepository>(),
    authRepository: context.read<AuthRepository>(),
    onUnexpectedError: context.read<UnexpectedErrorReporter>(),
  );
  late final DataExportCubit _export = DataExportCubit(
    accountCubit: _account,
    accountRepository: context.read<AccountRepository>(),
    database: context.read<AppDatabase>(),
    uid: context.read<AuthBloc>().state.user?.uid ?? '',
    onUnexpectedError: context.read<UnexpectedErrorReporter>(),
  );

  @override
  void initState() {
    super.initState();
    _export.init();
  }

  @override
  void dispose() {
    _export.close();
    _account.close();
    super.dispose();
  }

  Future<void> _download() async {
    final messenger = ScaffoldMessenger.of(context);
    // No await before this call: the re-authentication must start inside the
    // tap (a web popup opened later is blocked).
    final url = await _export.downloadUrl(
      promptPassword: () => showPasswordPromptDialog(context),
    );
    if (url == null || !mounted) return;
    var launched = false;
    try {
      launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      messenger.showAppSnack("Couldn't open the download link.");
    }
  }

  /// Whether to ask for a ZIP file (else JSON).
  bool _zip = false;

  void _request() => _export.request(
    promptPassword: () => showPasswordPromptDialog(context),
    zip: _zip,
  );

  @override
  Widget build(BuildContext context) {
    _zip = widget.suspended || isExportZipEnabled(context);
    return BlocBuilder<DataExportCubit, DataExportState>(
      bloc: _export,
      builder: (context, state) {
        final (primary, secondary) = _actions(state);
        return AppFormPage(
          title: 'Export data',
          onBack: () => leaveSettingsLeaf(context, AppRouter.exportDataPath),
          primary: primary,
          phoneSecondary: secondary,
          wideSecondary: secondary,
          children: [
            AppFormInset(
              top: AppSpacing.md,
              bottom: 18,
              child: _status(context, state),
            ),
            if (state.unsaved)
              AppFormInset(
                bottom: 18,
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      const Text(
                        'Your export is still available here. You may lose '
                        'access if you restart the app.',
                      ),
                      AppPillButton(
                        label: 'Retry saving',
                        variant: AppButtonVariant.text,
                        onPressed: _export.retrySaving,
                      ),
                    ],
                  ),
                ),
              ),
            SettingsGroup(
              title: "What's inside",
              rows: const [
                SettingsRow(
                  icon: DzIcons.person,
                  title: 'Profile and accounts you follow',
                ),
                SettingsRow(
                  icon: DzIcons.document,
                  title: 'Posts, articles and photos',
                ),
                SettingsRow(
                  icon: DzIcons.plans,
                  title: 'Plans you hosted or joined',
                ),
                SettingsRow(
                  icon: DzIcons.mail,
                  title: 'Messages',
                  subtitle:
                      'Not the encrypted ones: only your devices can read them',
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.smd),
              child: Text(
                "You can run one export at a time. We may ask you to confirm "
                "it's you before the download.",
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: AppTypeTokens.weightBody,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The actions of each phase. Each goes straight to its handler (the
  /// re-authentication must start inside the tap).
  (AppFormAction?, AppFormAction?) _actions(DataExportState state) {
    final again = AppFormAction(
      label: 'Request a new export',
      onPressed: _request,
    );
    return switch (state.phase) {
      DataExportPhase.idle => (
        AppFormAction(label: 'Request export', onPressed: _request),
        null,
      ),
      DataExportPhase.requesting || DataExportPhase.waiting => (
        const AppFormAction(label: 'Preparing…', onPressed: null),
        null,
      ),
      DataExportPhase.ready => (
        AppFormAction(
          label: state.export?.isZip ?? false ? 'Download ZIP' : 'Download',
          icon: DzIcons.download,
          busy: state.refreshing,
          busySemanticsLabel: 'Getting a fresh link',
          onPressed: _download,
        ),
        again,
      ),
      DataExportPhase.checkBackLater => (
        AppFormAction(label: 'Check again', onPressed: _export.resume),
        null,
      ),
      DataExportPhase.expired => (again, null),
      // A mapped error shows its own retry (or none).
      DataExportPhase.failed when state.error != null => (null, null),
      DataExportPhase.failed when state.jobFailed => (again, null),
      DataExportPhase.failed => (
        AppFormAction(
          label: 'Retry',
          onPressed: _export.canResume ? _export.resume : _request,
        ),
        null,
      ),
    };
  }

  /// The one part of the page that changes from phase to phase.
  Widget _status(BuildContext context, DataExportState state) {
    if (state.error case final error?) {
      return AppErrorView(
        error: error,
        onRetry: _export.canResume ? _export.resume : _request,
      );
    }
    final (title, line) = switch (state.phase) {
      DataExportPhase.idle => (
        'A copy of your data',
        widget.suspended
            ? 'One file, available for 7 days'
            : 'One ${_zip ? 'ZIP' : 'JSON'} file, available for 7 days',
      ),
      DataExportPhase.requesting => ('Requesting your export', ''),
      DataExportPhase.waiting => (
        'Preparing your export',
        'This page updates by itself',
      ),
      DataExportPhase.checkBackLater => (
        'Still preparing your export',
        'It is taking longer than expected. Please check back later; you can '
            'also reopen this page.',
      ),
      DataExportPhase.ready => (
        'Your export is ready',
        state.linkRefreshed
            ? 'Link refreshed, tap Download again'
            : switch (state.export?.expiresAt) {
                final until? =>
                  'Available until ${formatScheduledTime(until, use24Hour: MediaQuery.alwaysUse24HourFormatOf(context))}',
                null => '',
              },
      ),
      DataExportPhase.expired => (
        'This export has expired',
        'Request a new one to download your data',
      ),
      DataExportPhase.failed => (
        "Your export isn't ready",
        state.jobFailed
            ? 'We could not prepare it. Please try again.'
            : state.authFailure?.message ??
                  'Something went wrong. Please try again.',
      ),
    };
    return AppStatusCard(
      icon: state.phase == DataExportPhase.failed
          ? DzIcons.warning
          : DzIcons.download,
      title: title,
      message: line,
      busy:
          state.phase == DataExportPhase.requesting ||
          state.phase == DataExportPhase.waiting,
      tone: state.phase == DataExportPhase.failed
          ? AppNoteTone.danger
          : AppNoteTone.info,
    );
  }
}
