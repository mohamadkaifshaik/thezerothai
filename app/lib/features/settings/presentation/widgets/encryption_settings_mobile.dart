import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../messages/presentation/e2ee/encryption_copy.dart';
import '../../../messages/presentation/e2ee/widgets/claim_headline.dart';

class EncryptionSettingsHero extends StatelessWidget {
  const EncryptionSettingsHero({super.key});

  @override
  Widget build(BuildContext context) {
    return ClaimVisibilityBuilder(
      builder: (context, claim) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: AppPalette.navy,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push(AppRouter.encryptionAboutPath),
            child: Stack(
              children: [
                const Positioned(
                  top: -60,
                  right: -60,
                  child: CustomPaint(size: Size.square(200), painter: _Rings()),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppPalette.phoneNavSelection,
                            borderRadius: BorderRadius.circular(
                              AppRadius.thumb,
                            ),
                          ),
                          child: const DzIcon(
                            DzIcons.lock,
                            size: 22,
                            color: AppPalette.tealElectric,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        header: true,
                        child: Text(
                          claim
                              ? 'Your messages are locked to your devices'
                              : 'Manage your encrypted messages',
                          style: const TextStyle(
                            fontSize: AppFontSize.heading,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                            color: AppPalette.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        claim
                            ? 'Only the devices below can read your chats. Not even Dzeroth can.'
                            : 'See which devices are set up and learn how encrypted messages work.',
                        style: const TextStyle(
                          fontSize: AppFontSize.label,
                          height: 20 / 14,
                          color: AppPalette.mutedOnDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Rings extends CustomPainter {
  const _Rings();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawCircle(
      center,
      45,
      paint..color = AppPalette.tealElectric.withValues(alpha: .3),
    );
    canvas.drawCircle(
      center,
      80,
      paint..color = AppPalette.tealElectric.withValues(alpha: .15),
    );
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => false;
}

class EncryptionSettingsDeviceGroup extends StatelessWidget {
  const EncryptionSettingsDeviceGroup({
    super.key,
    required this.count,
    required this.showRemovalNote,
    required this.rows,
  });

  final int? count;
  final bool showRemovalNote;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel(
            count == null ? 'YOUR DEVICES' : 'YOUR DEVICES \u00b7 $count',
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: light ? AppPalette.white : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              boxShadow: const [
                BoxShadow(
                  color: AppShadows.navy5,
                  offset: Offset(0, 2),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: rows),
            ),
          ),
          if (showRemovalNote)
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: _DetailText(
                'Don\u2019t recognise a device? Remove it. People in your encrypted chats can see a notice when your devices change.',
              ),
            ),
        ],
      ),
    );
  }
}

class EncryptionSettingsTroubleshooting extends StatelessWidget {
  const EncryptionSettingsTroubleshooting({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: BorderSide(
        color: light
            ? AppPalette.settingsSignOutBorder
            : theme.colorScheme.outline,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionLabel('TROUBLESHOOTING'),
          Material(
            color: light ? AppPalette.white : theme.colorScheme.surface,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push(AppRouter.resetEncryptionPath),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            kResetTitle,
                            style: TextStyle(
                              fontSize: AppFontSize.row,
                              fontWeight: FontWeight.w700,
                              color: light
                                  ? AppPalette.danger
                                  : theme.colorScheme.error,
                            ),
                          ),
                          const _DetailText(
                            'Only if messages won\u2019t open. Earlier encrypted messages on this device are deleted.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    DzIcon(
                      DzIcons.chevronRight,
                      size: 18,
                      strokeWidth: 2.2,
                      color: light
                          ? AppPalette.text2
                          : theme.colorScheme.onSurface,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 22, 8, 10),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppFontSize.caption,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.5,
            color: theme.brightness == Brightness.light
                ? AppPalette.text2
                : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _DetailText extends StatelessWidget {
  const _DetailText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: AppFontSize.small,
        height: 19 / 13,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
