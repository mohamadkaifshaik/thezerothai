import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../domain/message_pins.dart';

const kPinLabel = 'Pin';
const kUnpinLabel = 'Unpin';

/// The pinned messages of a chat, over its thread: one at a time, the last
/// pinned first. A tap goes to it and shows the next one.
class PinnedBar extends StatefulWidget {
  const PinnedBar({super.key, required this.pinned, required this.onOpen});

  final List<PinnedMessage> pinned;
  final ValueChanged<String> onOpen;

  static const barKey = ValueKey('pinned-bar');

  @override
  State<PinnedBar> createState() => _PinnedBarState();
}

class _PinnedBarState extends State<PinnedBar> {
  int _at = 0;

  @override
  void didUpdateWidget(PinnedBar old) {
    super.didUpdateWidget(old);
    // A new pin comes first.
    if (old.pinned.firstOrNull?.messageId !=
            widget.pinned.firstOrNull?.messageId ||
        _at >= widget.pinned.length) {
      _at = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pinned = widget.pinned;
    if (pinned.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shown = pinned[_at];
    final title = pinned.length == 1
        ? 'Pinned message'
        : 'Pinned message ${_at + 1} of ${pinned.length}';
    return DecoratedBox(
      key: PinnedBar.barKey,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: AppInkWell(
            onTap: () {
              widget.onOpen(shown.messageId);
              if (pinned.length > 1) {
                setState(() => _at = (_at + 1) % pinned.length);
              }
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    DzIcon(
                      DzIcons.pin,
                      size: 20,
                      color: context.appColors.accentText,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: context.appColors.accentText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            shown.line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
