import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

Color unsentRule(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? AppPalette.notificationDividerLight
    : context.appColors.hairline;

TextStyle unsentMetadataStyle(BuildContext context) => TextStyle(
  fontSize: AppFontSize.small,
  height: 16 / 13,
  fontWeight: FontWeight.w400,
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

class UnsentHint extends StatelessWidget {
  const UnsentHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: Text(text, style: unsentMetadataStyle(context)),
  );
}

class UnsentEmpty extends StatelessWidget {
  const UnsentEmpty({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(40, 64, 40, 60),
    child: Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: AppFontSize.heading,
              height: 24 / 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: unsentMetadataStyle(context)
              .copyWith(fontSize: AppFontSize.body, height: 19 / 15),
        ),
      ],
    ),
  );
}

class UnsentCard extends StatelessWidget {
  const UnsentCard({
    super.key,
    required this.content,
    this.action,
    this.selected,
    this.onTap,
    this.semanticLabel,
  });

  final Widget content;
  final Widget? action;
  final bool? selected;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checked = selected;
    final label = semanticLabel;
    final contentRow = Padding(
      padding: const EdgeInsets.all(15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (checked != null) ...[
            ExcludeSemantics(
              child: ExcludeFocus(
                child: IgnorePointer(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Transform.scale(
                      scale: 26 / 18,
                      child: Checkbox(
                        value: checked,
                        onChanged: (_) {},
                        fillColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.selected)
                              ? context.appColors.accentText
                              : Colors.transparent,
                        ),
                        checkColor: theme.brightness == Brightness.light
                            ? AppPalette.white
                            : AppPalette.navy,
                        side: BorderSide(
                          width: 18 * 2 / 26,
                          color: theme.brightness == Brightness.light
                              ? AppPalette.uiBorderOnLight
                              : theme.colorScheme.outline,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: label == null ? content : ExcludeSemantics(child: content),
          ),
          if (action case final trailing?) ...[
            const SizedBox(width: 12),
            trailing,
          ],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Material(
        color: theme.brightness == Brightness.light
            ? AppPalette.white
            : theme.colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          side: BorderSide(
            width: 1.5,
            color: checked == true
                ? (theme.brightness == Brightness.light
                      ? AppPalette.teal
                      : context.appColors.selectedIndicator)
                : unsentRule(context),
          ),
        ),
        child: label != null
            ? Semantics(
                container: true,
                button: checked == null && onTap != null,
                checked: checked,
                label: label,
                explicitChildNodes: true,
                onTap: onTap,
                child: InkWell(
                  onTap: onTap,
                  excludeFromSemantics: true,
                  child: contentRow,
                ),
              )
            : contentRow,
      ),
    );
  }
}

class UnsentPreview extends StatelessWidget {
  const UnsentPreview(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: AppFontSize.body,
      height: 21 / 15,
      fontWeight: FontWeight.w400,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}

class UnsentSelectionBar extends StatelessWidget {
  const UnsentSelectionBar({
    super.key,
    required this.allSelected,
    required this.count,
    required this.onSelectAll,
    required this.onDelete,
  });

  final bool allSelected;
  final int count;
  final VoidCallback? onSelectAll;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    const size = Size.fromHeight(50);
    const shape = StadiumBorder();
    const textStyle = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w700,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(height: 1, thickness: 1, color: unsentRule(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: size,
                    shape: shape,
                    textStyle: textStyle,
                    foregroundColor: colors.onSurface,
                    side: BorderSide(
                      width: 1.5,
                      color: light
                          ? AppPalette.uiBorderOnLight
                          : colors.outline,
                    ),
                  ),
                  onPressed: onSelectAll,
                  child: Text(
                    allSelected ? 'Deselect all' : 'Select all',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: size,
                    shape: shape,
                    textStyle: textStyle,
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                    disabledBackgroundColor: unsentRule(context),
                    disabledForegroundColor: colors.onSurfaceVariant,
                  ),
                  onPressed: count == 0 ? null : onDelete,
                  child: Text(
                    count == 0 ? 'Delete' : 'Delete ($count)',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
