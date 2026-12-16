import 'dart:math' as math;

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _ratio(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Auth audit Phase 3: the colours the sign-in screens put text in meet WCAG
/// AA (4.5:1) on the page surface in both themes: body and labels, muted
/// helper text, accent links and buttons, and error text.
void main() {
  for (final brightness in Brightness.values) {
    test('${brightness.name}: auth text colours meet 4.5:1 on the surface', () {
      final theme = buildAppTheme(brightness: brightness);
      final scheme = theme.colorScheme;
      final colors = theme.extension<AppColors>()!;
      final surface = scheme.surface;
      final text = {
        'onSurface': scheme.onSurface,
        'onSurfaceVariant (helper, body of notes)': scheme.onSurfaceVariant,
        'accentText (links, the pending-link actions)': colors.accentText,
        'error (form errors)': scheme.error,
      };
      text.forEach((name, color) {
        expect(
          _ratio(color, surface),
          greaterThanOrEqualTo(4.5),
          reason: '$name on surface (${brightness.name})',
        );
      });
    });
  }
}
