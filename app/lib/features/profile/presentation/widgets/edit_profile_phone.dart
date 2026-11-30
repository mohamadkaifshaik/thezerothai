part of '../edit_profile_screen.dart';

const _editProfileNoteInk = AppPalette.text2;

TextStyle _editProfileText(
  double size,
  Color color, {
  FontWeight weight = FontWeight.w400,
  double height = 1.2,
}) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height,
);

Widget _editProfilePhoneHeader(
  BuildContext context, {
  required VoidCallback? onClose,
  required VoidCallback? onSave,
  required bool saving,
}) {
  final theme = Theme.of(context);
  final ink = theme.brightness == Brightness.light
      ? AppPalette.navy
      : theme.colorScheme.onSurface;
  final rule = AppPostDetail.rule(context);
  return Column(
    children: [
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 14, 12, 14),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Close',
              onPressed: onClose,
              icon: Icon(Icons.close, color: ink, size: 22),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Edit profile',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _editProfileText(20, ink, weight: FontWeight.w800),
                ),
              ),
            ),
            AppPillButton(
              label: 'Save',
              size: AppButtonSize.composeHeader,
              variant: AppButtonVariant.navy,
              compact: true,
              disabledFill: theme.brightness == Brightness.light
                  ? AppPostDetail.ruleLight
                  : null,
              busy: saving,
              busySemanticsLabel: 'Saving',
              onPressed: onSave,
            ),
          ],
        ),
      ),
      Divider(height: 1, thickness: 1, color: rule),
    ],
  );
}

Widget _editProfilePhoneCover(Widget avatar) => SizedBox(
  height: 164,
  child: Stack(
    children: [
      const SizedBox(
        key: ValueKey('edit-profile-phone-cover'),
        height: 120,
        width: double.infinity,
        child: ColoredBox(
          color: AppPalette.navy,
          child: CustomPaint(painter: _EditProfileCoverRings()),
        ),
      ),
      PositionedDirectional(start: 16, top: 76, child: avatar),
    ],
  ),
);

Widget _editProfileHandle(
  BuildContext context,
  String handle,
  VoidCallback? onHandle,
) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final light = theme.brightness == Brightness.light;
  final ink = light ? AppPalette.navy : colors.onSurface;
  final muted = light ? AppPostDetail.mutedLight : colors.onSurfaceVariant;
  final rule = AppPostDetail.rule(context);
  final noteInk = light ? _editProfileNoteInk : colors.onSurfaceVariant;
  return Material(
    color: light ? AppPalette.white : colors.surfaceContainer,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: rule),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onHandle,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Handle',
                    style: _editProfileText(15, ink, weight: FontWeight.w700),
                  ),
                  Text('@$handle', style: _editProfileText(14, muted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right, size: 18, color: noteInk),
          ],
        ),
      ),
    ),
  );
}

Widget _editProfileNotice(BuildContext context) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final light = theme.brightness == Brightness.light;
  final noteInk = light ? _editProfileNoteInk : colors.onSurfaceVariant;
  return DecoratedBox(
    decoration: BoxDecoration(
      color: light
          ? AppPostDetail.repliesBackgroundLight
          : colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: noteInk),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your name and photo also update on your recent posts.',
              style: _editProfileText(13, noteInk, height: 19 / 13),
            ),
          ),
        ],
      ),
    ),
  );
}

class _EditProfileCoverRings extends CustomPainter {
  const _EditProfileCoverRings();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final origin = Offset(size.width - 70, 40);
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawCircle(
      origin,
      70,
      paint..color = AppPalette.tealElectric.withValues(alpha: 0.3),
    );
    canvas.drawCircle(
      origin,
      120,
      paint..color = AppPalette.tealElectric.withValues(alpha: 0.15),
    );
  }

  @override
  bool shouldRepaint(_EditProfileCoverRings oldDelegate) => false;
}
