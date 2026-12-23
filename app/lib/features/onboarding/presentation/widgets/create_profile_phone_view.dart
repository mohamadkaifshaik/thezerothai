import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/inputs/lower_case_text_formatter.dart';
import '../../../../shared/widgets/primitives/inputs/max_runes_text_formatter.dart';
import '../../../account/presentation/widgets/delete_account_link.dart';
import '../../../profile/domain/profile_extras_rules.dart'
    show kMaxDisplayNameLength;
import '../../domain/handle_rules.dart';
import '../../domain/onboarding_steps.dart';
import '../bloc/onboarding_state.dart';
import '../profile_photo_step_screen.dart' show ProfilePhotoCircle;
import '../../../../core/widgets/states/app_tap_area.dart';

class CreateProfilePhoneView extends StatelessWidget {
  const CreateProfilePhoneView({
    super.key,
    required this.state,
    required this.displayNameController,
    required this.handleController,
    required this.onNameChanged,
    required this.onHandleChanged,
    required this.onHandleChosen,
    required this.suggestions,
    required this.onSubmit,
    required this.onSignOut,
    required this.onPickPhoto,
    required this.photo,
    required this.pickingPhoto,
  });

  final OnboardingState state;
  final TextEditingController displayNameController;
  final TextEditingController handleController;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onHandleChanged;
  final ValueChanged<String> onHandleChosen;
  final List<String> suggestions;
  final VoidCallback? onSubmit;
  final VoidCallback onSignOut;
  final VoidCallback? onPickPhoto;
  final Uint8List? photo;
  final bool pickingPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final ink = colors.onSurface;
    final muted = colors.onSurfaceVariant;
    final accent = colors.primary;
    final status = state.handleCheckStatus;
    final issue =
        status == HandleCheckStatus.unavailable &&
        state.handleCheckMessage != kHandleFormatMessage;
    final message = switch (status) {
      HandleCheckStatus.checking => 'Checking availability…',
      HandleCheckStatus.available => 'Handle is available',
      HandleCheckStatus.unavailable when issue =>
        state.handleCheckMessage.isEmpty
            ? kHandleTakenMessage
            : state.handleCheckMessage,
      HandleCheckStatus.unknown => state.handleCheckMessage,
      _ => kHandleFormatHint,
    };
    final messageColor = issue
        ? colors.error
        : status == HandleCheckStatus.available
        ? accent
        : muted;
    final pickPhoto = onPickPhoto;
    // The fields hold what Continue sends: they stay put while it is in
    // flight (onboarding audit P3), as the photo circle already does.
    final editable = !state.isSubmitting;

    final form = Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'WELCOME TO DZEROTH',
            style: _profileText(
              13,
              16,
              FontWeight.w700,
              accent,
            ).copyWith(letterSpacing: 2),
          ),
          const SizedBox(height: 6),
          Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                text: 'Create your ',
                children: [
                  TextSpan(
                    text: 'profile',
                    style: TextStyle(color: accent),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
              style: AppTextStyles.dzHeadlineL(theme)
                  .copyWith(fontVariations: const [FontVariation('opsz', 14)]),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Pick a handle. Say who you are. You can change both later.',
            style: _profileText(15, 21, FontWeight.w400, muted),
          ),
          if (pickPhoto != null) ...[
            const SizedBox(height: 22),
            Row(
              spacing: 16,
              children: [
                ProfilePhotoCircle(
                  preview: photo,
                  busy: pickingPhoto || state.isSubmitting,
                  onTap: pickPhoto,
                  placeholder: CustomPaint(
                    painter: _ProfilePhotoPlaceholder(
                      fill: colors.surfaceContainerHigh,
                      outline: colors.outline,
                      accent: accent,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        'Add a photo',
                        style: _profileText(15, 19, FontWeight.w700, ink),
                      ),
                      Text(
                        'Faces help people trust a plan.',
                        style: _profileText(13, 16, FontWeight.w400, muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 22),
          _ProfileField(
            label: 'Display name',
            controller: displayNameController,
            action: TextInputAction.next,
            hint: 'Your name',
            enabled: editable,
            onChanged: onNameChanged,
          ),
          const SizedBox(height: 16),
          _ProfileField(
            label: 'Handle',
            controller: handleController,
            action: TextInputAction.done,
            isHandle: true,
            hasError: issue,
            enabled: editable,
            onChanged: onHandleChanged,
          ),
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: _profileText(13, 16, FontWeight.w600, messageColor),
            ),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              key: const ValueKey('handle-suggestions'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final handle in suggestions)
                  AppTapArea(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: dark
                            ? colors.primaryContainer
                            : AppThread.highlight,
                        foregroundColor: accent,
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        shape: const StadiumBorder(),
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: _profileText(14, 17, FontWeight.w600),
                      ),
                      onPressed: editable ? () => onHandleChosen(handle) : null,
                      child: Text('@$handle'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: viewport.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [_progress(colors), form],
                      ),
                      _actions(colors),
                    ],
                  ),
                ),
                // Account deletion remains available below the initial view.
                const Center(child: DeleteAccountLink()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // No flag set is known before the profile exists, so this counts every
  // step there can be; the later steps count only the ones this account gets.
  static final _step = onboardingStepPosition(OnboardingStep.profile);

  Widget _progress(ColorScheme colors) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
    child: Semantics(
      label: 'Step ${_step.position} of ${_step.total}',
      excludeSemantics: true,
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Row(
              spacing: 6,
              children: [
                for (var step = 0; step < _step.total; step++)
                  Expanded(
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        color: step < _step.position
                            ? AppPalette.teal
                            : colors.surfaceContainerHighest,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '${_step.position} of ${_step.total}',
            style: _profileText(
              13,
              16,
              FontWeight.w600,
              colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _actions(ColorScheme colors) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        FilledButton(
          style: FilledButton.styleFrom(
            // The theme's inverse pair is navy on light and pearl on dark
            // (app_theme.dart), the same ink this button always used.
            backgroundColor: colors.inverseSurface,
            foregroundColor: colors.onInverseSurface,
            disabledBackgroundColor: colors.surfaceContainerHighest,
            disabledForegroundColor: colors.onSurfaceVariant,
            minimumSize: const Size(0, 54),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: const StadiumBorder(),
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: _profileText(16, 20, FontWeight.w700),
          ),
          onPressed: onSubmit,
          child: state.isSubmitting
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        color: colors.onSurfaceVariant,
                        strokeWidth: 2,
                      ),
                    ),
                    const Flexible(child: Text('Continue')),
                  ],
                )
              : const Text('Continue'),
        ),
        AppTapArea(
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurfaceVariant,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(vertical: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
              textStyle: _profileText(14, 17, FontWeight.w600),
            ),
            onPressed: onSignOut,
            child: const Text('Sign out'),
          ),
        ),
      ],
    ),
  );
}

TextStyle _profileText(
  double size,
  double line,
  FontWeight weight, [
  Color? color,
]) => TextStyle(
  fontFamily: AppFonts.body,
  fontVariations: const [FontVariation('opsz', 14)],
  fontSize: size,
  height: line / size,
  fontWeight: weight,
  leadingDistribution: TextLeadingDistribution.even,
  letterSpacing: 0,
  color: color,
);

class _ProfileField extends StatelessWidget {
  const _ProfileField({
    required this.label,
    required this.controller,
    required this.action,
    required this.onChanged,
    this.hint,
    this.isHandle = false,
    this.hasError = false,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final TextInputAction action;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool isHandle;
  final bool hasError;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide(color: hasError ? colors.error : colors.outline),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              label,
              style: _profileText(14, 19, FontWeight.w600, colors.onSurface),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            enabled: enabled,
            textInputAction: action,
            autocorrect: !isHandle,
            enableSuggestions: !isHandle,
            autofillHints: [
              isHandle ? AutofillHints.newUsername : AutofillHints.name,
            ],
            textCapitalization: isHandle
                ? TextCapitalization.none
                : TextCapitalization.words,
            // The display name stops at the server's limit (audit P3-12).
            inputFormatters: isHandle
                ? const [LowerCaseTextFormatter()]
                : const [MaxRunesTextFormatter(kMaxDisplayNameLength)],
            style: _profileText(16, 20, FontWeight.w400, colors.onSurface),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: colors.surfaceContainerLowest,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 16,
              ),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(
                  width: 2,
                  color: hasError ? colors.error : colors.primary,
                ),
              ),
              hintText: hint,
              hintStyle: _profileText(16, 20, FontWeight.w400, muted),
              prefixIconConstraints: const BoxConstraints(minWidth: 31),
              prefixIcon: isHandle
                  ? ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: Text(
                          '@',
                          style: _profileText(16, 20, FontWeight.w400, muted),
                        ),
                      ),
                    )
                  : null,
            ),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ProfilePhotoPlaceholder extends CustomPainter {
  const _ProfilePhotoPlaceholder({
    required this.fill,
    required this.outline,
    required this.accent,
  });

  final Color fill;
  final Color outline;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawOval(bounds, Paint()..color = fill);
    final stroke = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addOval(bounds.deflate(1));
    final ring = path.computeMetrics().first;
    final dash = ring.length / 28;
    for (var i = 0; i < 28; i++) {
      canvas.drawPath(ring.extractPath(i * dash, (i + .65) * dash), stroke);
    }
    canvas.save();
    canvas.translate((size.width - 28) / 2, (size.height - 28) / 2);
    canvas.scale(28 / 24);
    stroke
      ..color = accent
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(4, 8)
        ..lineTo(7, 8)
        ..lineTo(9, 5)
        ..lineTo(15, 5)
        ..lineTo(17, 8)
        ..lineTo(20, 8)
        ..lineTo(20, 19)
        ..lineTo(4, 19)
        ..close(),
      stroke,
    );
    canvas.drawCircle(const Offset(12, 13), 3.5, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ProfilePhotoPlaceholder oldDelegate) =>
      fill != oldDelegate.fill ||
      outline != oldDelegate.outline ||
      accent != oldDelegate.accent;
}
