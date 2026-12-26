import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../buttons/app_text_action.dart';

/// The heading of a section: a [title] (announced as a header) and an optional
/// text action at the end of its line ([actionLabel] + [onAction], given
/// together or not at all). Purely presentational.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.smd,
      AppSpacing.md,
      0,
    ),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        spacing: AppSpacing.smd,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.dzHeadingS(Theme.of(context)),
              ),
            ),
          ),
          if (onAction case final onAction?)
            // A long label wraps at large text before the title is lost.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .45),
              child: AppTextAction(label: actionLabel!, onPressed: onAction),
            ),
        ],
      ),
    ),
  );
}
