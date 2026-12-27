import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import 'app_choice_field.dart';

/// What a field collects. It decides the autofill hints, the keyboard and the
/// text-entry flags, so a credential field cannot ship without hints.
enum AppFieldKind {
  email(
    autofillHints: [AutofillHints.email],
    keyboardType: TextInputType.emailAddress,
  ),
  username(
    autofillHints: [AutofillHints.username],
    keyboardType: TextInputType.text,
  ),
  currentPassword(
    autofillHints: [AutofillHints.password],
    keyboardType: TextInputType.text,
    isSecret: true,
  ),
  newPassword(
    autofillHints: [AutofillHints.newPassword],
    keyboardType: TextInputType.text,
    isSecret: true,
  ),
  oneTimeCode(
    autofillHints: [AutofillHints.oneTimeCode],
    keyboardType: TextInputType.number,
  ),

  /// Taken letter by letter: a handle, a web address, a word to type again.
  /// Never corrected; autofill hints are optional.
  verbatim(autofillHints: <String>[], keyboardType: TextInputType.text),

  /// Free text; autofill hints are optional (see [AppTextField.autofillHints]).
  plain(autofillHints: <String>[], keyboardType: TextInputType.text);

  const AppFieldKind({
    required this.autofillHints,
    required this.keyboardType,
    this.isSecret = false,
  });

  /// Platform autofill hints for this kind (empty for [verbatim] and
  /// [plain]).
  final List<String> autofillHints;
  final TextInputType keyboardType;

  /// Passwords start obscured and get a show/hide toggle.
  final bool isSecret;

  /// Autocorrect is off and the keyboard learns nothing, so that secrets and
  /// handles do not get into its dictionary. Suggestions are off too, but for
  /// the keyboards of an email and a web address.
  bool get isCredential => this != plain;

  /// The caller may name the autofill hints.
  bool get takesHints => this == plain || this == verbatim;
}

/// The one text field of the app's forms: its [label] above an outlined box,
/// and under it the [error] or the [helper], with the count ("9 / 50") at the
/// end of the same line. The borders and the fill are the theme's.
///
/// Fields that are a page to write on, a chat box, a search or part of the
/// photo editor are not form fields and keep their own look.
///
/// Semantics: the field carries the label, the count, and the helper or the
/// error, and says that it is invalid. The error is also a live region, so it
/// is spoken once when it appears or changes; a helper with a [helperColor]
/// (how a check went) is one too. An error is never colour alone: it has an
/// icon.
///
/// The field is keyed `field-<label>`, or `field-<fieldName>`.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.kind = AppFieldKind.plain,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.hint,
    this.helper,
    this.helperColor,
    this.error,
    this.limit,
    this.remaining,
    this.minLines,
    this.maxLines = 1,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.fieldName,
    this.semanticsLabel,
    this.gapAbove = 0,
    this.keepsMessageLine = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.autofillHints,
    this.onTap,
    this.onChanged,
    this.onSubmitted,
  }) : assert(
         autofillHints == null ||
             kind == AppFieldKind.plain ||
             kind == AppFieldKind.verbatim,
         'the other kinds have autofill hints of their own',
       ),
       assert(
         suffixIcon == null ||
             kind != AppFieldKind.currentPassword &&
                 kind != AppFieldKind.newPassword,
         'a secret has its show and hide button there',
       );

  /// In sentence case, above the box.
  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final AppFieldKind kind;
  final bool enabled;

  /// A stored value, with a [suffixIcon] that acts on it (Edit profile's
  /// Remove).
  final bool readOnly;
  final bool autofocus;

  /// In the box while it is empty.
  final String? hint;

  /// Under the box; an [error] takes its place.
  final String? helper;

  /// The [helper]'s colour when it says how a check went; it is then
  /// announced as it changes.
  final Color? helperColor;
  final String? error;

  /// The characters allowed, and those left under it: the count shows with
  /// both.
  final int? limit;
  final int? remaining;
  final int? minLines;

  /// Null: as many as the text takes.
  final int? maxLines;

  /// Always before the text ("@").
  final String? prefixText;

  /// A muted glyph before the text.
  final DzIconData? prefixIcon;

  /// Not for a secret [kind], which has its show and hide button there.
  final Widget? suffixIcon;
  final String? fieldName;

  /// In place of [label] when spoken.
  final String? semanticsLabel;

  /// Over the label, in a form that does not space its fields itself.
  final double gapAbove;

  /// Leaves room for one line of [error] or [helper], so that the page does
  /// not move when it comes.
  final bool keepsMessageLine;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;

  /// For a [kind] without hints of its own ([AppFieldKind.takesHints]).
  final List<String>? autofillHints;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// From the top of the field to its box, to place a button beside the box.
  static double boxTop(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(_labelLine) + _labelGap;

  static const double _labelLine = 18;
  static const double _labelGap = 7;

  /// The autofill hints this field passes to the platform.
  List<String> get effectiveAutofillHints =>
      kind.takesHints ? autofillHints ?? const <String>[] : kind.autofillHints;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscured = widget.kind.isSecret;

  String? get _error => (widget.error ?? '').isEmpty ? null : widget.error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fields = theme.inputDecorationTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    final textStyle = appFieldTextStyle(theme);
    final kind = widget.kind;
    final hints = widget.effectiveAutofillHints;
    final multiline = widget.maxLines != 1;
    final keyboard =
        widget.keyboardType ??
        (multiline ? TextInputType.multiline : kind.keyboardType);
    // Without suggestions Android draws a password keyboard, which has not
    // the keys of an email or a web address.
    final addressKeys =
        keyboard == TextInputType.emailAddress || keyboard == TextInputType.url;
    final error = _error;
    final left = widget.limit == null ? null : widget.remaining;
    final spokenCount = switch (left) {
      null => '',
      < 0 => '. Characters over the limit: ${-left}',
      _ => '. Characters remaining: $left',
    };
    final border = error == null ? fields.enabledBorder : fields.errorBorder;
    return Padding(
      padding: EdgeInsets.only(top: widget.gapAbove),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(widget.label, style: appFieldLabelStyle(theme)),
          ),
          const SizedBox(height: AppTextField._labelGap),
          Semantics(
            label: '${widget.semanticsLabel ?? widget.label}$spokenCount',
            hint: error ?? widget.helper,
            validationResult: error == null
                ? SemanticsValidationResult.none
                : SemanticsValidationResult.invalid,
            child: TextField(
              key: ValueKey('field-${widget.fieldName ?? widget.label}'),
              controller: widget.controller,
              focusNode: widget.focusNode,
              enabled: widget.enabled,
              readOnly: widget.readOnly,
              autofocus: widget.autofocus,
              obscureText: kind.isSecret && _obscured,
              minLines: widget.minLines,
              maxLines: widget.maxLines,
              textInputAction: widget.textInputAction,
              textCapitalization: widget.textCapitalization,
              keyboardType: keyboard,
              autocorrect: !kind.isCredential,
              enableSuggestions: !kind.isCredential || addressKeys,
              // Not into a keyboard's dictionary either.
              enableIMEPersonalizedLearning: !kind.isCredential,
              onTap: widget.onTap,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              inputFormatters: widget.inputFormatters,
              autofillHints: hints.isEmpty ? null : hints,
              style: textStyle,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                isDense: true,
                constraints: const BoxConstraints(minHeight: 52),
                hintText: widget.hint,
                hintStyle: textStyle?.copyWith(color: muted),
                prefixIcon: switch (widget.prefixIcon) {
                  final icon? => DzIcon(
                    icon,
                    size: AppIconSize.md,
                    color: muted,
                  ),
                  null => null,
                },
                prefixIconConstraints: const BoxConstraints(minWidth: 42),
                prefix: switch (widget.prefixText) {
                  final text? => ExcludeSemantics(
                    child: Text(text, style: textStyle),
                  ),
                  null => null,
                },
                // Shows the prefix of an empty field too.
                floatingLabelBehavior: FloatingLabelBehavior.always,
                suffixIcon: kind.isSecret ? _eye(muted) : widget.suffixIcon,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.fieldHorizontal,
                  vertical: (widget.minLines ?? widget.maxLines ?? 1) == 1
                      ? 14
                      : AppSpacing.smd,
                ),
                enabledBorder: border,
                disabledBorder: border,
                focusedBorder: error == null
                    ? fields.focusedBorder
                    : fields.focusedErrorBorder,
              ),
            ),
          ),
          if (error != null ||
              widget.helper != null ||
              left != null ||
              widget.keepsMessageLine)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(child: _message(theme)),
                  if (left != null)
                    ExcludeSemantics(
                      child: Text(
                        '${widget.limit! - left} / ${widget.limit}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: left < 0 ? theme.colorScheme.error : muted,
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

  Widget _eye(Color color) => IconButton(
    tooltip: _obscured ? 'Show password' : 'Hide password',
    icon: DzIcon(
      _obscured ? DzIcons.eye : DzIcons.eyeOff,
      size: AppIconSize.md,
      color: color,
    ),
    onPressed: widget.enabled
        ? () => setState(() => _obscured = !_obscured)
        : null,
  );

  /// The error, else the helper. A plain helper is spoken with the field.
  Widget _message(ThemeData theme) {
    final error = _error;
    final text = error ?? widget.helper;
    if (text == null) {
      return widget.keepsMessageLine
          ? ExcludeSemantics(child: Text('', style: theme.textTheme.bodySmall))
          : const SizedBox.shrink();
    }
    final color = error == null
        ? widget.helperColor ?? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.error;
    final line = Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(color: color),
    );
    if (error == null && widget.helperColor == null) {
      return ExcludeSemantics(child: line);
    }
    return KeyedSubtree(
      key: ValueKey('app-text-field-${error == null ? 'helper' : 'error'}'),
      child: Semantics(
        container: true,
        liveRegion: true,
        label: text,
        excludeSemantics: true,
        child: error == null
            ? line
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xs,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: DzIcon(
                      DzIcons.warning,
                      size: AppIconSize.sm,
                      color: color,
                    ),
                  ),
                  Expanded(child: line),
                ],
              ),
      ),
    );
  }
}
