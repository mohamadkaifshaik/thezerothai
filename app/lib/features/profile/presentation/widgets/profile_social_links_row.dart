import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Supported profile link icon categories.
enum ProfileSocialPlatform {
  personal,
  x,
  instagram,
  facebook,
  youtube,
  linkedin,
}

/// Classifies [uri] by host into a known social platform or [ProfileSocialPlatform.personal].
ProfileSocialPlatform classifySocialLink(Uri uri) {
  final host = uri.host.toLowerCase();
  bool matches(String domain) => host == domain || host.endsWith('.$domain');
  if (matches('x.com') || matches('twitter.com')) {
    return ProfileSocialPlatform.x;
  }
  if (matches('instagram.com')) return ProfileSocialPlatform.instagram;
  if (matches('facebook.com') || matches('fb.com')) {
    return ProfileSocialPlatform.facebook;
  }
  if (matches('youtube.com') || matches('youtu.be')) {
    return ProfileSocialPlatform.youtube;
  }
  if (matches('linkedin.com')) return ProfileSocialPlatform.linkedin;
  return ProfileSocialPlatform.personal;
}

/// Human-readable label for a [ProfileSocialPlatform].
String socialPlatformLabel(ProfileSocialPlatform platform) => switch (platform) {
  ProfileSocialPlatform.personal => 'Website',
  ProfileSocialPlatform.x => 'X',
  ProfileSocialPlatform.instagram => 'Instagram',
  ProfileSocialPlatform.facebook => 'Facebook',
  ProfileSocialPlatform.youtube => 'YouTube',
  ProfileSocialPlatform.linkedin => 'LinkedIn',
};

/// Horizontal single-row icon strip for a profile's website and social links.
///
/// Recognises X, Instagram, Facebook, YouTube, and LinkedIn by host and draws
/// a clean brand glyph for each; every other URL uses a link icon.
class ProfileSocialLinksRow extends StatelessWidget {
  const ProfileSocialLinksRow({
    super.key,
    required this.uris,
    this.onDark = false,
    this.interactive = true,
    this.onOpen,
  });

  final List<Uri> uris;
  final bool onDark;
  final bool interactive;
  final void Function(Uri uri)? onOpen;

  @override
  Widget build(BuildContext context) {
    final seen = <Uri>{};
    final links = [
      for (final uri in uris)
        if (seen.add(uri)) uri,
    ];
    if (links.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, uri) in links.indexed) ...[
            if (index > 0) const SizedBox(width: AppSpacing.xs),
            _SocialIconButton(
              uri: uri,
              platform: classifySocialLink(uri),
              onDark: onDark,
              onTap: interactive && onOpen != null ? () => onOpen!(uri) : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _SocialIconButton extends StatelessWidget {
  const _SocialIconButton({
    required this.uri,
    required this.platform,
    required this.onDark,
    this.onTap,
  });

  final Uri uri;
  final ProfileSocialPlatform platform;
  final bool onDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = socialPlatformLabel(platform);
    final tooltip = uri.host.isEmpty ? label : '$label · ${uri.host}';
    final iconColor = onDark ? AppPalette.pearl : colors.onSurface;
    final bgColor = onDark
        ? AppProfileLayout.onDarkFill
        : colors.surfaceContainerHigh;
    final borderColor = onDark
        ? AppPalette.white.withValues(alpha: 0.16)
        : colors.outlineVariant;

    final glyph = switch (platform) {
      ProfileSocialPlatform.personal => Icon(
        Icons.link_rounded,
        size: 18,
        color: onDark ? AppPalette.tealElectric : context.appColors.accentText,
      ),
      ProfileSocialPlatform.x => CustomPaint(
        size: const Size.square(16),
        painter: _XIconPainter(iconColor),
      ),
      ProfileSocialPlatform.instagram => CustomPaint(
        size: const Size.square(17),
        painter: _InstagramIconPainter(iconColor),
      ),
      ProfileSocialPlatform.facebook => CustomPaint(
        size: const Size.square(17),
        painter: _FacebookIconPainter(iconColor),
      ),
      ProfileSocialPlatform.youtube => CustomPaint(
        size: const Size(19, 14),
        painter: _YouTubeIconPainter(iconColor),
      ),
      ProfileSocialPlatform.linkedin => CustomPaint(
        size: const Size.square(16),
        painter: _LinkedInIconPainter(iconColor),
      ),
    };

    return Semantics(
      link: onTap != null,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTapTarget,
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: bgColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: borderColor),
                  ),
                  child: SizedBox.square(
                    dimension: 38,
                    child: Center(child: glyph),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _XIconPainter extends CustomPainter {
  const _XIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(18.244, 2.25)
      ..lineTo(21.552, 2.25)
      ..lineTo(14.325, 10.51)
      ..lineTo(22.827, 21.75)
      ..lineTo(16.17, 21.75)
      ..lineTo(10.956, 14.933)
      ..lineTo(4.99, 21.75)
      ..lineTo(1.68, 21.75)
      ..lineTo(9.41, 12.915)
      ..lineTo(1.254, 2.25)
      ..lineTo(8.08, 2.25)
      ..lineTo(12.793, 8.481)
      ..close()
      ..moveTo(17.083, 19.77)
      ..lineTo(18.916, 19.77)
      ..lineTo(7.084, 4.126)
      ..lineTo(5.117, 4.126)
      ..close();
    path.fillType = PathFillType.evenOdd;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_XIconPainter oldDelegate) => oldDelegate.color != color;
}

class _InstagramIconPainter extends CustomPainter {
  const _InstagramIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(2.5, 2.5, 19, 19),
        const Radius.circular(5.5),
      ),
      stroke,
    );
    canvas.drawCircle(const Offset(12, 12), 4.2, stroke);
    canvas.drawCircle(
      const Offset(17.4, 6.6),
      1.25,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_InstagramIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _FacebookIconPainter extends CustomPainter {
  const _FacebookIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(14.5, 13.5)
      ..lineTo(17, 13.5)
      ..lineTo(18, 9.5)
      ..lineTo(14.5, 9.5)
      ..lineTo(14.5, 7.5)
      ..cubicTo(14.5, 6.47, 14.5, 5.5, 16.5, 5.5)
      ..lineTo(18, 5.5)
      ..lineTo(18, 2.14)
      ..cubicTo(17.674, 2.097, 16.443, 2, 15.143, 2)
      ..cubicTo(12.428, 2, 10.5, 3.657, 10.5, 6.7)
      ..lineTo(10.5, 9.5)
      ..lineTo(7.5, 9.5)
      ..lineTo(7.5, 13.5)
      ..lineTo(10.5, 13.5)
      ..lineTo(10.5, 22)
      ..lineTo(14.5, 22)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FacebookIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _YouTubeIconPainter extends CustomPainter {
  const _YouTubeIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 17);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1.5, 1.5, 21, 14),
        const Radius.circular(4.2),
      ),
      stroke,
    );
    final play = Path()
      ..moveTo(9.8, 5.4)
      ..lineTo(15.6, 8.5)
      ..lineTo(9.8, 11.6)
      ..close();
    canvas.drawPath(play, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_YouTubeIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _LinkedInIconPainter extends CustomPainter {
  const _LinkedInIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(2.5, 9, 4, 12.5),
        const Radius.circular(0.8),
      ),
      paint,
    );
    canvas.drawCircle(const Offset(4.5, 4.8), 2.3, paint);
    final n = Path()
      ..moveTo(9.5, 9)
      ..lineTo(13.3, 9)
      ..lineTo(13.3, 10.8)
      ..cubicTo(14.1, 9.4, 15.5, 8.6, 17.5, 8.6)
      ..cubicTo(20.6, 8.6, 21.8, 10.6, 21.8, 13.9)
      ..lineTo(21.8, 21.5)
      ..lineTo(17.8, 21.5)
      ..lineTo(17.8, 14.8)
      ..cubicTo(17.8, 13.1, 17.3, 12.1, 15.9, 12.1)
      ..cubicTo(14.4, 12.1, 13.5, 13.1, 13.5, 14.8)
      ..lineTo(13.5, 21.5)
      ..lineTo(9.5, 21.5)
      ..close();
    canvas.drawPath(n, paint);
  }

  @override
  bool shouldRepaint(_LinkedInIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
