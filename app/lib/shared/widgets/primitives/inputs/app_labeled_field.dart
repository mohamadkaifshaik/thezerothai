import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A text field the way the designs draw it: its [label] above an outlined
/// field, and under it the [error] or the [helper] with the count ("9 / 50")
/// at the end. The field is keyed `field-<label>` so tests and callers find it
/// without the label living inside the decoration.
///
/// The label is spoken as the field's own name (the [TextField] sits in a
/// [Semantics] carrying it), not read a second time as loose text. [remaining]
/// is the characters left under [limit]; the count shows with both.
/// [readOnly] with a [suffixIcon] is a stored value with an action in it
/// (Edit profile's Remove).
class AppLabeledField extends StatelessWidget {
  const AppLabeledField({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    this.limit,
    this.remaining,
    this.error,
    this.helper,
    this.hint,
    this.minLines,
    this.maxLines = 1,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.plainText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.obscureText = false,
    this.suffixIcon,
    this.prefixIcon,
    this.fieldName,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
    this.autofillHints,
    this.prefixText,
    this.helperColor,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final int? limit;
  final int? remaining;
  final String? error;
  final String? helper;
  final String? hint;
  final int? minLines;
  final int maxLines;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;

  /// No autocorrect and no suggestions (a web address).
  final bool plainText;
  final bool readOnly;
  final bool autofocus;
  final bool obscureText;
  final Widget? suffixIcon;

  /// A muted glyph before the text.
  final IconData? prefixIcon;

  /// The field's key is `field-<fieldName>`; [label] when null.
  final String? fieldName;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;

  /// Muted, always before the text ("@").
  final String? prefixText;

  /// The [helper]'s colour when it says how a check went; it is then
  /// announced as it changes.
  final Color? helperColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final muted = colors.onSurfaceVariant;
    final errorColor = light ? AppPalette.danger : colors.error;
    final inputStyle = TextStyle(
      fontFamily: AppFonts.body,
      color: colors.onSurface,
      fontSize: AppFontSize.row,
      height: 1.25,
    );
    final small = inputStyle.copyWith(
      color: muted,
      fontSize: AppFontSize.small,
      height: 1.2,
    );
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide(
        color: error != null
            ? errorColor
            : light
            ? AppPalette.uiBorderOnLight
            : colors.outline,
      ),
    );
    final left = limit == null ? null : remaining;
    final spokenCount = switch (left) {
      null => '',
      < 0 => '. Characters over the limit: ${-left}',
      _ => '. Characters remaining: $left',
    };
    final caption = error ?? helper;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              style: inputStyle.copyWith(
                fontSize: AppFontSize.label,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: '$label$spokenCount',
            child: TextField(
              key: ValueKey('field-${fieldName ?? label}'),
              controller: controller,
              enabled: enabled,
              readOnly: readOnly,
              autofocus: autofocus,
              obscureText: obscureText,
              minLines: minLines,
              maxLines: maxLines,
              textInputAction: textInputAction,
              textCapitalization: textCapitalization,
              keyboardType: keyboardType,
              autocorrect: !plainText,
              enableSuggestions: !plainText,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              inputFormatters: inputFormatters,
              autofillHints: autofillHints,
              style: inputStyle,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                isDense: true,
                constraints: const BoxConstraints(minHeight: 52),
                filled: true,
                fillColor: light ? AppPalette.white : colors.surfaceContainer,
                hintText: hint,
                hintStyle: inputStyle.copyWith(color: muted),
                prefixIcon: switch ((prefixIcon, prefixText)) {
                  (final icon?, _) => Icon(
                    icon,
                    size: AppIconSize.md,
                    color: muted,
                  ),
                  (_, final text?) => ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 14),
                      child: Text(
                        text,
                        style: inputStyle.copyWith(color: muted),
                      ),
                    ),
                  ),
                  _ => null,
                },
                prefixIconConstraints: BoxConstraints(
                  minWidth: prefixIcon == null ? 0 : 42,
                ),
                suffixIcon: suffixIcon,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 16,
                ),
                border: outline,
                enabledBorder: outline,
                disabledBorder: outline,
                focusedBorder: outline.copyWith(
                  borderSide: BorderSide(
                    color: error == null ? colors.primary : errorColor,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
          if (caption != null || left != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.sm,
                children: [
                  Expanded(
                    child: caption == null
                        ? const SizedBox.shrink()
                        : Semantics(
                            container: true,
                            liveRegion: error != null || helperColor != null,
                            child: Text(
                              caption,
                              style: small.copyWith(
                                color: error == null
                                    ? helperColor
                                    : errorColor,
                              ),
                            ),
                          ),
                  ),
                  if (left != null)
                    ExcludeSemantics(
                      child: Text(
                        '${limit! - left} / $limit',
                        style: small.copyWith(
                          color: left < 0 ? errorColor : null,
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
