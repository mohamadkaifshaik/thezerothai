import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'character_counter.dart';

/// A text field the way the designs draw it (dz.css `.field`): its [label]
/// above a filled field, the counter under it at the end, then the [error] or
/// the [helper]. The field is keyed `field-<label>` so tests and callers find
/// it without the label living inside the decoration.
///
/// The label is spoken as the field's own name (the [TextField] sits in a
/// [Semantics] carrying it), not read a second time as loose text. [remaining]
/// is the characters left under the field's limit; null shows no counter.
/// [readOnly] with a [suffixIcon] is a stored value with an action in it
/// (Edit profile's Remove).
class AppLabeledField extends StatelessWidget {
  const AppLabeledField({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    this.remaining,
    this.inlineCounterLimit,
    this.error,
    this.helper,
    this.helperMaxLines,
    this.hint,
    this.minLines,
    this.maxLines = 1,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.plainText = false,
    this.readOnly = false,
    this.suffixIcon,
    this.prefixIcon,
    this.fieldName,
    this.onChanged,
    this.inputFormatters,
    this.autofillHints,
    this.prefixText,
    this.helperColor,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final int? remaining;

  /// Shows used/limit beside the label and uses the taller outlined input.
  final int? inlineCounterLimit;
  final String? error;
  final String? helper;
  final int? helperMaxLines;
  final String? hint;
  final int? minLines;
  final int maxLines;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;

  /// No autocorrect and no suggestions (a web address).
  final bool plainText;
  final bool readOnly;
  final Widget? suffixIcon;

  /// A muted glyph before the text (inline style).
  final IconData? prefixIcon;

  /// The field's key is `field-<fieldName>`; [label] when null.
  final String? fieldName;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;

  /// Muted, always before the text ("@"; inline style).
  final String? prefixText;

  /// The [helper]'s colour when it says how a check went (inline style); it
  /// is then announced as it changes.
  final Color? helperColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final left = remaining;
    final limit = inlineCounterLimit;
    final inline = limit != null;
    final light = theme.brightness == Brightness.light;
    final ink = colors.onSurface;
    final muted = colors.onSurfaceVariant;
    final errorColor = light ? AppPalette.danger : colors.error;
    final inputStyle = TextStyle(
      fontFamily: AppFonts.body,
      color: ink,
      fontSize: AppFontSize.row,
      height: 1.25,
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
    final count = !inline || left == null
        ? ''
        : left < 0
        ? '. Characters over the limit: ${-left}'
        : '. Characters remaining: $left';
    final caption = error ?? helper;
    final labelText = Text(
      label,
      style: inline
          ? inputStyle.copyWith(
              fontSize: AppFontSize.label,
              height: 1.2,
              fontWeight: FontWeight.w700,
            )
          : theme.textTheme.labelMedium?.copyWith(
              color: context.appColors.text2,
            ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: inline
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: labelText),
                      if (left != null)
                        Text(
                          '${limit - left}/$limit',
                          style: inputStyle.copyWith(
                            color: left < 0 ? errorColor : muted,
                            fontSize: AppFontSize.caption,
                            height: 1.2,
                          ),
                        ),
                    ],
                  )
                : labelText,
          ),
          const SizedBox(height: 6),
          Semantics(
            label: '$label$count',
            child: TextField(
              key: ValueKey('field-${fieldName ?? label}'),
              controller: controller,
              enabled: enabled,
              readOnly: readOnly,
              minLines: minLines,
              maxLines: maxLines,
              textInputAction: textInputAction,
              textCapitalization: textCapitalization,
              keyboardType: keyboardType,
              autocorrect: !plainText,
              enableSuggestions: !plainText,
              onChanged: onChanged,
              inputFormatters: inputFormatters,
              autofillHints: autofillHints,
              style: inline ? inputStyle : null,
              textAlignVertical: inline ? TextAlignVertical.center : null,
              decoration: inline
                  ? InputDecoration(
                      isDense: true,
                      constraints: const BoxConstraints(minHeight: 52),
                      filled: true,
                      fillColor: light
                          ? AppPalette.white
                          : colors.surfaceContainer,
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
                            padding: const EdgeInsetsDirectional.only(
                              start: 14,
                            ),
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
                    )
                  : InputDecoration(
                      hintText: hint,
                      errorText: error,
                      helperText: helper,
                      helperMaxLines: helperMaxLines,
                      suffixIcon: suffixIcon,
                      counter: left == null
                          ? null
                          : CharacterCounter(remaining: left),
                    ),
            ),
          ),
          if (inline && caption != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Semantics(
                liveRegion: error != null || helperColor != null,
                child: Text(
                  caption,
                  style: inputStyle.copyWith(
                    color: error == null ? helperColor ?? muted : errorColor,
                    fontSize: AppFontSize.small,
                    height: 1.2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
