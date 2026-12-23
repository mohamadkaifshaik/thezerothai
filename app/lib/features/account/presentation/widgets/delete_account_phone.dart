import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/layout/settings_phone_style.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

class DeleteAccountPhone extends StatelessWidget {
  const DeleteAccountPhone({
    super.key,
    required this.onCancel,
    required this.onExport,
    required this.onDelete,
    required this.working,
    required this.confirmation,
    required this.password,
    required this.retained,
    this.status,
  });

  final VoidCallback? onCancel;
  final VoidCallback? onExport;
  final VoidCallback? onDelete;
  final bool working;
  final Widget confirmation;
  final Widget? password;
  final String retained;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final dark = SettingsPhoneStyle.isDark(context);
    final colors = Theme.of(context).colorScheme;
    final ink = SettingsPhoneStyle.ink(context);
    final bodyInk = dark ? colors.onSurfaceVariant : AppPalette.text2;
    final rule = AppPostDetail.rule(context);
    final danger = dark ? colors.error : AppPalette.danger;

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
                          onPressed: onCancel,
                          padding: EdgeInsets.zero,
                          icon: DzIcon(DzIcons.back, size: 22, color: ink),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Delete account',
                            style: _text(
                              ink,
                              22,
                              26,
                              FontWeight.w800,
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
                    Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: dark
                            ? colors.errorContainer
                            : AppPalette.dangerSurfaceLight,
                        borderRadius: BorderRadius.circular(AppRadius.field),
                      ),
                      child: DzIcon(DzIcons.trash, size: 26, color: danger),
                    ),
                    const SizedBox(height: 14),
                    Semantics(
                      header: true,
                      child: Text(
                        'Leaving DZEROTH?',
                        style: _text(
                          ink,
                          28,
                          34,
                          FontWeight.w800,
                        ).copyWith(letterSpacing: -0.7),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'This is permanent and cannot be undone. We delete your:',
                      style: _text(bodyInk, 15, 22),
                    ),
                    const SizedBox(height: 10),
                    for (final item in const [
                      'Profile, posts, replies and articles',
                      'Photos and other media you uploaded',
                      'Lists, bookmarks and followers',
                      'Follows, blocks and mutes',
                    ])
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 20,
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: 3,
                                top: MediaQuery.textScalerOf(context).scale(9),
                              ),
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: bodyInk,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox.square(dimension: 5),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(item, style: _text(bodyInk, 15, 24)),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    _ExportCard(onTap: onExport),
                    const SizedBox(height: 20),
                    confirmation,
                    if (password case final password?) ...[
                      const SizedBox(height: 14),
                      password,
                    ],
                    if (status case final status?) ...[
                      const SizedBox(height: 12),
                      status,
                    ],
                    const SizedBox(height: 16),
                    Text(
                      retained,
                      style: _text(SettingsPhoneStyle.muted(context), 13, 19),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppPillButton(
                    label: 'Delete my account',
                    onPressed: onDelete,
                    variant: AppButtonVariant.danger,
                    size: AppButtonSize.authSubmit,
                    busy: working,
                    busySemanticsLabel: 'Deleting account',
                  ),
                  const SizedBox(height: 8),
                  AppTapArea(
                    child: TextButton(
                      onPressed: onCancel,
                      style: TextButton.styleFrom(
                        foregroundColor: ink,
                        minimumSize: const Size(0, 44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        textStyle: _text(ink, 15, 18, FontWeight.w700),
                      ),
                      child: const Text('Cancel'),
                    ),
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

class _ExportCard extends StatelessWidget {
  const _ExportCard({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = SettingsPhoneStyle.isDark(context);
    final colors = Theme.of(context).colorScheme;
    final ink = SettingsPhoneStyle.ink(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      side: BorderSide(color: AppPostDetail.rule(context)),
    );
    return Material(
      color: SettingsPhoneStyle.card(context),
      shape: shape,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark
                      ? colors.primaryContainer
                      : AppPalette.drawerTileTeal,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: DzIcon(
                  DzIcons.download,
                  size: 20,
                  color: dark ? colors.onPrimaryContainer : AppPalette.tealText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Download my data first',
                      style: _text(ink, 15, 18, FontWeight.w700),
                    ),
                    Text(
                      'Keep a copy before you go.',
                      style: _text(SettingsPhoneStyle.muted(context), 13, 16),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              DzIcon(
                DzIcons.chevronRight,
                size: 18,
                strokeWidth: 2.2,
                color: dark ? colors.onSurfaceVariant : AppPalette.text2,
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
  double lineHeight, [
  FontWeight weight = FontWeight.w400,
]) => TextStyle(
  fontFamily: AppFonts.body,
  color: color,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
);
