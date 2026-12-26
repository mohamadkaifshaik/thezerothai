import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../primitives/buttons/app_ink_well.dart';

/// The box around something a post carries: an article, a link preview, a
/// quoted post. One corner, one border, clipped, on the page's surface.
class PostAttachmentFrame extends StatelessWidget {
  const PostAttachmentFrame({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  static final BorderRadius radius = BorderRadius.circular(
    AppRadius.postAttachment,
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: radius,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    // Callers name the action themselves.
    child: onTap == null
        ? child
        : AppInkWell(
            borderRadius: radius,
            onTap: onTap,
            excludeFromSemantics: true,
            child: child,
          ),
  );
}
