import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../domain/beacon_labels.dart';
import '../../../domain/beacon_text_rules.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../bloc/beacons_state.dart' show BeaconsAudience;

const kNewPlanPhoneActivities = [
  pb.BeaconActivity.BEACON_ACTIVITY_COFFEE,
  pb.BeaconActivity.BEACON_ACTIVITY_MEAL,
  pb.BeaconActivity.BEACON_ACTIVITY_STUDY,
  pb.BeaconActivity.BEACON_ACTIVITY_SPORTS,
];

/// The phone New plan artboard. State and submission belong to the route.
class NewPlanPhone extends StatelessWidget {
  const NewPlanPhone({
    super.key,
    required this.busy,
    required this.onClose,
    required this.onPost,
    required this.activity,
    required this.onActivity,
    required this.title,
    required this.titleError,
    required this.start,
    required this.durationMinutes,
    required this.onPickDate,
    required this.onPickTime,
    required this.timeError,
    required this.venue,
    required this.venueError,
    required this.spots,
    required this.onSpots,
    required this.details,
    required this.detailsError,
    required this.audiences,
    required this.audience,
    required this.onAudience,
    required this.submitError,
    required this.extras,
  });

  final bool busy;
  final VoidCallback onClose;
  final VoidCallback? onPost;
  final pb.BeaconActivity activity;
  final ValueChanged<pb.BeaconActivity> onActivity;
  final TextEditingController title;
  final String? titleError;
  final DateTime start;
  final int durationMinutes;
  final VoidCallback onPickDate;
  final VoidCallback onPickTime;
  final String? timeError;
  final TextEditingController venue;
  final String? venueError;
  final int spots;
  final ValueChanged<int> onSpots;
  final TextEditingController details;
  final String? detailsError;
  final List<BeaconsAudience> audiences;
  final BeaconsAudience audience;
  final ValueChanged<BeaconsAudience> onAudience;
  final Widget? submitError;
  final List<Widget> extras;

  static Color canvas(BuildContext context) => _light(context)
      ? AppPalette.pearl
      : Theme.of(context).colorScheme.surface;

  String get _duration {
    if (durationMinutes % 60 != 0) return '$durationMinutes min';
    final hours = durationMinutes ~/ 60;
    return '$hours ${hours == 1 ? 'hr' : 'hrs'}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    return Column(
      children: [
        _Header(busy: busy, onClose: onClose, onPost: onPost),
        Expanded(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding:
                  const EdgeInsets.fromLTRB(16, 16, 16, 24) +
                  shellBottomInsets(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The reference ends after the audience pills. The
                  // app's extra controls start on the next scroll section.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (viewport.maxHeight - 16).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Heading('Pick a plan', color: colors.ink),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, row) {
                            final twoColumns =
                                MediaQuery.textScalerOf(context).scale(13) >
                                    17 ||
                                row.maxWidth < 270;
                            final count = twoColumns ? 2 : 4;
                            final width =
                                (row.maxWidth - (count - 1) * 8) / count;
                            return Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final option in kNewPlanPhoneActivities)
                                  SizedBox(
                                    width: width,
                                    child: _ActivityTile(
                                      activity: option,
                                      selected: activity == option,
                                      onPressed: busy
                                          ? null
                                          : () => onActivity(option),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                        _TextField(
                          label: 'What’s the plan?',
                          fieldKey: 'Title',
                          hint: 'e.g. Filter coffee & sketching',
                          controller: title,
                          error: titleError,
                          enabled: !busy,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _ScheduleCard(
                                label: 'Date',
                                value: DateFormat('EEE, d MMM').format(start),
                                tooltip: 'Pick a date',
                                onPressed: busy ? null : onPickDate,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _ScheduleCard(
                                label: 'Time · Duration',
                                value:
                                    '${formatScheduledClock(start)} · $_duration',
                                tooltip: 'Pick a time',
                                onPressed: busy ? null : onPickTime,
                              ),
                            ),
                          ],
                        ),
                        _FieldError(timeError),
                        const SizedBox(height: 10),
                        _MeetingPoint(
                          controller: venue,
                          enabled: !busy,
                          error: venueError,
                        ),
                        const SizedBox(height: 14),
                        _OpenSpots(
                          value: spots,
                          onChanged: busy ? null : onSpots,
                        ),
                        const SizedBox(height: 14),
                        _TextField(
                          label: 'Details',
                          hint: 'Anything people should know? Cost, what to bring…',
                          controller: details,
                          error: detailsError,
                          enabled: !busy,
                          multiline: true,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${beaconTextLength(details.text)}/$kBeaconDetailsMaxLength',
                          textAlign: TextAlign.end,
                          style: _style(12, FontWeight.w400, colors.muted),
                        ),
                        const SizedBox(height: 7),
                        _Heading('Who can join', color: colors.ink),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final option in audiences)
                              _AudiencePill(
                                label: option.name,
                                selected: option == audience,
                                onPressed: busy
                                    ? null
                                    : () => onAudience(option),
                              ),
                          ],
                        ),
                        ?submitError,
                      ],
                    ),
                  ),
                  ...extras,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

bool _light(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light;

class _PlanColors {
  _PlanColors(BuildContext context)
    : light = _light(context),
      scheme = Theme.of(context).colorScheme;

  final bool light;
  final ColorScheme scheme;

  Color get ink => light ? AppPalette.navy : scheme.onSurface;
  Color get muted => light ? AppPalette.mutedOnLight : scheme.onSurfaceVariant;
  Color get surface => light ? AppPalette.white : scheme.surfaceContainerLow;
  Color get outline => light ? AppPalette.uiBorderOnLight : scheme.outline;
  Color get rule => light ? AppPostDetail.ruleLight : scheme.outlineVariant;
  Color get teal => light ? AppPalette.tealText : scheme.primary;
  Color get tealBorder => light ? AppPalette.teal : scheme.primary;
  Color get tealFill => light ? AppThread.highlight : scheme.primaryContainer;
  Color get stepper => light
      ? AppPostDetail.repliesBackgroundLight
      : scheme.surfaceContainerHighest;
  Color get selectedFill => light ? AppPalette.navy : scheme.onSurface;
  Color get selectedInk => light ? AppPalette.white : scheme.surface;
}

TextStyle _style(double size, FontWeight weight, Color color) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  height: 1.2,
  fontWeight: weight,
  letterSpacing: 0,
  color: color,
);

class _Heading extends StatelessWidget {
  const _Heading(this.label, {required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(label, style: _style(14, FontWeight.w700, color)),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.busy,
    required this.onClose,
    required this.onPost,
  });

  final bool busy;
  final VoidCallback onClose;
  final VoidCallback? onPost;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.rule)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 77),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 9),
          child: LayoutBuilder(
            builder: (context, row) => Row(
              children: [
                SizedBox.square(
                  dimension: 44,
                  child: IconButton(
                    tooltip: 'Discard plan',
                    onPressed: busy ? null : onClose,
                    style: IconButton.styleFrom(
                      foregroundColor: colors.ink,
                      padding: EdgeInsets.zero,
                    ),
                    icon: const _PlanGlyph(_Glyph.close, size: 22),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'New plan',
                      style: _style(20, FontWeight.w800, colors.ink),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: row.maxWidth * .55),
                  child: AppPillButton(
                    label: 'Post plan',
                    variant: AppButtonVariant.navy,
                    size: AppButtonSize.composeHeader,
                    compact: true,
                    busy: busy,
                    busySemanticsLabel: 'Creating plan',
                    onPressed: onPost,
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

ButtonStyle _buttonStyle({
  required Color fill,
  required Color outline,
  required Color ink,
  required EdgeInsets padding,
  required double height,
  double radius = 16,
  AlignmentGeometry alignment = Alignment.center,
}) => TextButton.styleFrom(
  backgroundColor: fill,
  disabledBackgroundColor: fill,
  foregroundColor: ink,
  disabledForegroundColor: ink,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
  side: BorderSide(color: outline),
  padding: padding,
  minimumSize: Size(0, height),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  visualDensity: VisualDensity.standard,
  alignment: alignment,
);

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.activity,
    required this.selected,
    required this.onPressed,
  });

  final pb.BeaconActivity activity;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    final ink = selected ? colors.teal : colors.ink;
    final glyph = switch (activity) {
      pb.BeaconActivity.BEACON_ACTIVITY_COFFEE => _Glyph.coffee,
      pb.BeaconActivity.BEACON_ACTIVITY_MEAL => _Glyph.meal,
      pb.BeaconActivity.BEACON_ACTIVITY_STUDY => _Glyph.study,
      _ => _Glyph.sports,
    };
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: TextButton(
          onPressed: onPressed,
          style: _buttonStyle(
            fill: selected ? colors.tealFill : colors.surface,
            outline: selected ? colors.tealBorder : colors.rule,
            ink: ink,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            height: 72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PlanGlyph(glyph, size: 22),
              const SizedBox(height: 6),
              Text(
                activityLabel(activity),
                textAlign: TextAlign.center,
                style: _style(13, FontWeight.w700, ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.label,
    required this.value,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String value;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: TextButton(
        onPressed: onPressed,
        style: _buttonStyle(
          fill: colors.surface,
          outline: colors.outline,
          ink: colors.ink,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          height: 64,
          alignment: AlignmentDirectional.centerStart,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _style(12, FontWeight.w600, colors.muted)),
            Text(value, style: _style(15, FontWeight.w700, colors.ink)),
          ],
        ),
      ),
    );
  }
}

class _FieldSurface extends StatefulWidget {
  const _FieldSurface({required this.enabled, required this.builder});

  final bool enabled;
  final Widget Function(FocusNode) builder;

  @override
  State<_FieldSurface> createState() => _FieldSurfaceState();
}

class _FieldSurfaceState extends State<_FieldSurface> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    return ListenableBuilder(
      listenable: _focus,
      builder: (context, child) => Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: _focus.hasFocus ? colors.teal : colors.outline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          canRequestFocus: false,
          excludeFromSemantics: true,
          onTap: widget.enabled ? _focus.requestFocus : null,
          child: child,
        ),
      ),
      child: widget.builder(_focus),
    );
  }
}

InputDecoration _fieldHint(String hint, TextStyle style, {int lines = 1}) =>
    InputDecoration(
      hintText: hint,
      hintMaxLines: lines,
      hintStyle: style,
      isDense: true,
      isCollapsed: true,
      filled: false,
      contentPadding: EdgeInsets.zero,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );

class _MeetingPoint extends StatelessWidget {
  const _MeetingPoint({
    required this.controller,
    required this.enabled,
    required this.error,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldSurface(
          enabled: enabled,
          builder: (focus) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
              child: Row(
                children: [
                  IconTheme(
                    data: IconThemeData(color: colors.teal),
                    child: const _PlanGlyph(_Glyph.point, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Text(
                            'Meeting point · pick a public, named place',
                            style: _style(12, FontWeight.w600, colors.muted),
                          ),
                        ),
                        Semantics(
                          label: 'Meeting point. Pick a public, named place. No coordinates.',
                          child: TextField(
                            key: const ValueKey('field-Meeting point'),
                            controller: controller,
                            focusNode: focus,
                            enabled: enabled,
                            textInputAction: TextInputAction.done,
                            style: _style(15, FontWeight.w700, colors.ink),
                            decoration: _fieldHint(
                              'Add a meeting point',
                              _style(15, FontWeight.w700, colors.muted),
                            ),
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
        _FieldError(error),
      ],
    );
  }
}

class _OpenSpots extends StatelessWidget {
  const _OpenSpots({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    Widget button(String symbol, String label, bool allowed, int next) =>
        Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Semantics(
            label: label,
            child: TextButton(
              onPressed: allowed && onChanged != null
                  ? () => onChanged!(next)
                  : null,
              style: _buttonStyle(
                fill: colors.stepper,
                outline: Colors.transparent,
                ink: colors.ink,
                padding: EdgeInsets.zero,
                height: 44,
                radius: 22,
              ),
              child: SizedBox(
                width: 44,
                child: ExcludeSemantics(
                  child: Text(
                    symbol,
                    textAlign: TextAlign.center,
                    style: _style(
                      22,
                      FontWeight.w700,
                      allowed ? colors.ink : colors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Open spots',
                      style: _style(15, FontWeight.w700, colors.ink),
                    ),
                  ),
                  Text(
                    'Keep it small: 2 to 6 people.',
                    style: _style(13, FontWeight.w400, colors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            button('−', 'Fewer spots', value > kBeaconMinSpots, value - 1),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 28),
              child: Semantics(
                liveRegion: true,
                label: '$value open spots',
                excludeSemantics: true,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: _style(18, FontWeight.w800, colors.ink),
                ),
              ),
            ),
            const SizedBox(width: 4),
            button('+', 'More spots', value < kBeaconMaxSpots, value + 1),
          ],
        ),
      ),
    );
  }
}

class _TextField extends StatelessWidget {
  const _TextField({
    required this.label,
    this.fieldKey,
    required this.hint,
    required this.controller,
    required this.error,
    required this.enabled,
    this.multiline = false,
  });

  final String label;
  final String? fieldKey;
  final String hint;
  final TextEditingController controller;
  final String? error;
  final bool enabled;
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    final fontSize = multiline ? 15.0 : 16.0;
    final extraHeight =
        MediaQuery.textScalerOf(context).scale(fontSize) - fontSize;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(label, style: _style(14, FontWeight.w700, colors.ink)),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: _FieldSurface(
            enabled: enabled,
            builder: (focus) {
              final field = TextField(
                key: ValueKey('field-${fieldKey ?? label}'),
                controller: controller,
                focusNode: focus,
                enabled: enabled,
                expands: multiline,
                maxLines: multiline ? null : 1,
                keyboardType: multiline
                    ? TextInputType.multiline
                    : TextInputType.text,
                textInputAction: multiline
                    ? TextInputAction.newline
                    : TextInputAction.next,
                style: _style(fontSize, FontWeight.w400, colors.ink),
                decoration: _fieldHint(
                  hint,
                  _style(fontSize, FontWeight.w400, colors.muted),
                  lines: multiline ? 3 : 1,
                ),
              );
              return SizedBox(
                height: multiline ? 88 + extraHeight * 2 : 52 + extraHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: multiline ? 12 : 0,
                  ),
                  child: multiline ? field : Center(child: field),
                ),
              );
            },
          ),
        ),
        _FieldError(error),
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: _style(
            12,
            FontWeight.w400,
            Theme.of(context).colorScheme.error,
          ),
        ),
      ),
    );
  }
}

class _AudiencePill extends StatelessWidget {
  const _AudiencePill({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = _PlanColors(context);
    final ink = selected ? colors.selectedInk : colors.ink;
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: TextButton(
          onPressed: onPressed,
          style: _buttonStyle(
            fill: selected ? colors.selectedFill : colors.surface,
            outline: selected ? colors.selectedFill : colors.outline,
            ink: ink,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            height: 38,
            radius: 19,
          ),
          child: Text(label, style: _style(14, FontWeight.w600, ink)),
        ),
      ),
    );
  }
}

enum _Glyph { close, coffee, meal, study, sports, point }

class _PlanGlyph extends StatelessWidget {
  const _PlanGlyph(this.glyph, {required this.size});

  final _Glyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GlyphPainter(glyph, IconTheme.of(context).color!),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);

  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    switch (glyph) {
      case _Glyph.close:
        path
          ..moveTo(6, 6)
          ..lineTo(18, 18)
          ..moveTo(18, 6)
          ..lineTo(6, 18);
      case _Glyph.coffee:
        path
          ..moveTo(4, 9)
          ..lineTo(17, 9)
          ..lineTo(17, 14)
          ..quadraticBezierTo(17, 19, 12, 19)
          ..lineTo(9, 19)
          ..quadraticBezierTo(4, 19, 4, 14)
          ..close()
          ..moveTo(17, 10)
          ..lineTo(18.5, 10)
          ..arcToPoint(
            const Offset(18.5, 15),
            radius: const Radius.circular(2.5),
          )
          ..lineTo(17, 15)
          ..moveTo(8, 3)
          ..lineTo(8, 6)
          ..moveTo(12, 3)
          ..lineTo(12, 6);
      case _Glyph.meal:
        path
          ..moveTo(7, 3)
          ..lineTo(7, 21)
          ..moveTo(5, 3)
          ..lineTo(5, 7)
          ..arcToPoint(
            const Offset(9, 7),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(9, 3)
          ..moveTo(17, 3)
          ..cubicTo(15, 3, 14, 6, 14, 9)
          ..cubicTo(14, 12, 15, 13, 17, 13)
          ..lineTo(17, 21);
      case _Glyph.study:
        path
          ..addRect(const Rect.fromLTRB(4, 5, 11, 19))
          ..addRect(const Rect.fromLTRB(13, 5, 20, 19));
      case _Glyph.sports:
        path
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9))
          ..moveTo(3.5, 9)
          ..lineTo(20.5, 9)
          ..moveTo(3.5, 15)
          ..lineTo(20.5, 15)
          ..moveTo(12, 3)
          ..cubicTo(15, 6, 15, 18, 12, 21)
          ..moveTo(12, 3)
          ..cubicTo(9, 6, 9, 18, 12, 21);
      case _Glyph.point:
        path
          ..moveTo(12, 21)
          ..cubicTo(12, 21, 5, 14.8, 5, 9)
          ..arcToPoint(const Offset(19, 9), radius: const Radius.circular(7))
          ..cubicTo(19, 14.8, 12, 21, 12, 21)
          ..close()
          ..addOval(Rect.fromCircle(center: const Offset(12, 9), radius: 2.5));
    }
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
