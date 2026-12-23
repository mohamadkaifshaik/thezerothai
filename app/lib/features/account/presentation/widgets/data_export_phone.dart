import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/settings_phone_style.dart';
import '../bloc/data_export_cubit.dart';

class DataExportPhone extends StatelessWidget {
  const DataExportPhone({
    super.key,
    required this.state,
    required this.zipEnabled,
    required this.onBack,
    required this.onRequest,
    required this.onDownload,
    required this.onResume,
    required this.onRetry,
    this.failure,
    this.warning,
  });

  final DataExportState state;
  final bool zipEnabled;
  final VoidCallback onBack;
  final VoidCallback onRequest;
  final VoidCallback onDownload;
  final VoidCallback onResume;
  final VoidCallback? onRetry;
  final Widget? failure;
  final Widget? warning;

  @override
  Widget build(BuildContext context) {
    final ink = SettingsPhoneStyle.ink(context);
    final muted = SettingsPhoneStyle.muted(context);
    final accent = context.appColors.accentText;
    final rule = AppPostDetail.rule(context);
    final phase = state.phase;
    final ready = phase == DataExportPhase.ready;
    final zip = state.export?.isZip ?? zipEnabled;
    final step = switch (phase) {
      DataExportPhase.waiting || DataExportPhase.checkBackLater => 1,
      DataExportPhase.ready => 2,
      _ => 0,
    };
    final (label, action) = switch (phase) {
      DataExportPhase.idle => ('Request export', onRequest),
      DataExportPhase.requesting ||
      DataExportPhase.waiting => ('Preparing…', null),
      DataExportPhase.ready => (
        state.refreshing
            ? 'Getting a fresh link…'
            : zip
            ? 'Download as ZIP'
            : 'Download',
        state.refreshing ? null : onDownload,
      ),
      DataExportPhase.checkBackLater => ('Check again', onResume),
      DataExportPhase.expired => ('Request a new export', onRequest),
      DataExportPhase.failed => ('Try again', onRetry),
    };
    final notice = switch (phase) {
      DataExportPhase.checkBackLater =>
        'Your export is taking longer than expected. Please check '
            'back later; you can also reopen this page.',
      DataExportPhase.expired => 'This export has expired.',
      DataExportPhase.ready when state.linkRefreshed =>
        'Link refreshed. Tap the download button again.',
      DataExportPhase.ready when state.export?.downloadUrl == null =>
        "You may be asked to confirm it's you before the download.",
      _ => null,
    };

    return Scaffold(
      backgroundColor: SettingsPhoneStyle.background(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: rule)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 9),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Row(
                    children: [
                      SizedBox.square(
                        dimension: 44,
                        child: IconButton(
                          tooltip: 'Back',
                          onPressed: onBack,
                          padding: EdgeInsets.zero,
                          icon: DzIcon(DzIcons.back, size: 22, color: ink),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Download my data',
                            style: _text(
                              ink,
                              22,
                              26,
                              weight: FontWeight.w800,
                            ).copyWith(letterSpacing: -0.4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text.rich(
                        TextSpan(
                          text: 'Your data, ',
                          children: [
                            TextSpan(
                              text: 'your copy',
                              style: TextStyle(color: accent),
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                        style: _text(
                          ink,
                          28,
                          34,
                          weight: FontWeight.w800,
                        ).copyWith(letterSpacing: -0.7),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'A copy of the data we hold about you: your profile, '
                      'posts, plans, Lists and settings. Encrypted messages '
                      'are not included — only your devices can read them.',
                      style: _text(muted, 15, 22),
                    ),
                    const SizedBox(height: 22),
                    _ExportTimeline(step: step, zip: zip),
                    if (ready)
                      _ArchiveCard(
                        zip: zip,
                        expiresAt: state.export?.expiresAt,
                      ),
                    const SizedBox(height: 16),
                    Text(
                      'You can run one export at a time. Each file stays '
                      'available for 7 days.',
                      style: _text(muted, 13, 19),
                    ),
                    if (notice != null) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Text(notice, style: _text(muted, 13, 19)),
                      ),
                    ],
                    ?warning,
                    if (failure case final failure?) ...[
                      const SizedBox(height: 16),
                      failure,
                    ],
                  ],
                ),
              ),
            ),
            if (phase != DataExportPhase.failed || action != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Semantics(
                  liveRegion: true,
                  child: FilledButton(
                    onPressed: action,
                    style: FilledButton.styleFrom(
                      backgroundColor: context.appColors.strongPillFill,
                      foregroundColor: SettingsPhoneStyle.isDark(context)
                          ? context.appColors.strongPillLabel
                          : AppPalette.white,
                      disabledBackgroundColor:
                          context.appColors.disabledPillFill,
                      disabledForegroundColor:
                          SettingsPhoneStyle.isDark(context)
                          ? context.appColors.disabledPillLabel
                          : AppPalette.text2,
                      minimumSize: const Size(0, 54),
                      animationDuration: Duration.zero,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      textStyle: _text(ink, 16, 20, weight: FontWeight.w700),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(label, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ExportTimeline extends StatelessWidget {
  const _ExportTimeline({required this.step, required this.zip});

  final int step;
  final bool zip;

  @override
  Widget build(BuildContext context) {
    final dark = SettingsPhoneStyle.isDark(context);
    final colors = Theme.of(context).colorScheme;
    final ink = SettingsPhoneStyle.ink(context);
    final muted = SettingsPhoneStyle.muted(context);
    final card = SettingsPhoneStyle.card(context);
    final rule = AppPostDetail.rule(context);
    final completedFill = dark ? colors.primary : AppPalette.teal;
    final steps = [
      (
        'Request export',
        'We gather everything into one ${zip ? 'ZIP' : 'JSON'} file.',
      ),
      (
        'Preparing your export',
        'This page updates by itself. Usually a few minutes.',
      ),
      ('Download', 'A ${zip ? 'ZIP' : 'JSON'} you can open on any computer.'),
    ];

    return Semantics(
      container: true,
      label: 'Export progress',
      child: Column(
        children: [
          for (final (index, (title, description)) in steps.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Column(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: index < step
                                ? completedFill
                                : index == step
                                ? ink
                                : card,
                            border: index > step
                                ? Border.all(
                                    color: context.appColors.uiBorder,
                                    width: 2,
                                  )
                                : null,
                          ),
                          child: Text(
                            index < step ? '✓' : '${index + 1}',
                            style: _text(
                              index > step
                                  ? muted
                                  : dark
                                  ? colors.surface
                                  : AppPalette.white,
                              13,
                              16,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (index < steps.length - 1)
                          Expanded(
                            child: SizedBox(
                              width: 2,
                              child: ColoredBox(
                                color: index < step ? completedFill : rule,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 16),
                      child: Semantics(
                        container: true,
                        selected: index == step,
                        label: index < step ? 'Completed' : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: _text(
                                index <= step ? ink : muted,
                                15,
                                19,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Text(description, style: _text(muted, 13, 16)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ArchiveCard extends StatelessWidget {
  const _ArchiveCard({required this.zip, required this.expiresAt});

  final bool zip;
  final DateTime? expiresAt;

  static const _document = DzIconData([
    DzPathShape('M5 3h10l4 4v14H5zM15 3v4h4'),
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = SettingsPhoneStyle.isDark(context);
    final colors = Theme.of(context).colorScheme;
    final until = expiresAt;
    final status = until == null
        ? 'Ready'
        : 'Ready · available until ${DateFormat('d MMM').format(until.toLocal())}';

    return Semantics(
      liveRegion: true,
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: SettingsPhoneStyle.card(context),
            border: Border.all(color: AppPostDetail.rule(context)),
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark
                      ? colors.primaryContainer
                      : AppPalette.drawerTileTeal,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: DzIcon(
                  _document,
                  size: 22,
                  color: dark ? colors.onPrimaryContainer : AppPalette.tealText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'dzeroth-export.${zip ? 'zip' : 'json'}',
                      style: _text(
                        SettingsPhoneStyle.ink(context),
                        15,
                        19,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      status,
                      style: _text(SettingsPhoneStyle.muted(context), 13, 16),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle _text(
  Color color,
  double size,
  double lineHeight, {
  FontWeight weight = FontWeight.w400,
}) => TextStyle(
  color: color,
  fontFamily: AppFonts.body,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  letterSpacing: 0,
);
