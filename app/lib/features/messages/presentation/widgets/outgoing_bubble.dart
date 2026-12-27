import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../bloc/message_composer_cubit.dart';
import 'message_bubble.dart'
    show
        BubbleQuote,
        BubbleQuoteBlock,
        kBubbleMaxWidthFraction,
        messageBubbleDecoration,
        messageBubbleForeground,
        messageBubbleShape;

/// The status line under a bubble that is on its way.
const kOutgoingSendingText = 'Sending…';

/// The status line (and the whole tap target) of a bubble that failed.
const kOutgoingNotSentText = 'Not sent. Tap to retry';

/// A message the caller just sent, before the thread holds the server's copy.
/// Presentational.
///
/// - Sending: the own-message bubble dimmed, with "Sending…" under it.
/// - Failed: the bubble with "Not sent. Tap to retry" under it in the error
///   colour; the whole column is one 48dp target that calls [onRetry].
/// - Semantics: one node, "You said ..., sending" or "... Not sent. Tap to
///   retry" (a button).
class OutgoingBubble extends StatelessWidget {
  const OutgoingBubble({
    super.key,
    required this.message,
    required this.onRetry,
    this.topGap = AppSpacing.xs,
    this.quote,
  });

  final OutgoingMessage message;

  /// Called with the row's idempotency key when a failed bubble is tapped.
  final void Function(String localId) onRetry;

  /// The gap above (larger at the start of a group of own messages).
  final double topGap;

  /// The message this one replies to.
  final BubbleQuote? quote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final failed = message.status == OutgoingStatus.failed;
    final status = failed ? kOutgoingNotSentText : kOutgoingSendingText;
    final shape = messageBubbleShape(own: true, lastOfGroup: true);
    final decoration = messageBubbleDecoration(
      context,
      own: true,
      tombstone: false,
      shape: shape,
    );
    final quote = this.quote;
    final text = Text(
      message.text,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: messageBubbleForeground(context, own: true),
        fontWeight: AppTypeTokens.weightLabel,
      ),
    );
    final bubble = Opacity(
      opacity: failed ? 1 : 0.6,
      child: DecoratedBox(
        decoration: failed
            ? decoration.copyWith(border: Border.all(color: colors.error))
            : decoration,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppMessagesLayout.bubblePaddingH,
            vertical: AppMessagesLayout.bubblePaddingV,
          ),
          child: quote == null
              ? text
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BubbleQuoteBlock(
                      quote: quote,
                      own: true,
                      foreground: messageBubbleForeground(context, own: true),
                      onTap: null,
                    ),
                    const SizedBox(height: 6),
                    text,
                  ],
                ),
        ),
      ),
    );
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        bubble,
        ConstrainedBox(
          constraints: failed
              ? const BoxConstraints(minHeight: AppSpacing.minTapTarget)
              : const BoxConstraints(),
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              status,
              style: theme.textTheme.bodySmall?.copyWith(
                color: failed ? colors.error : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: AppSpacing.md,
        end: AppSpacing.md,
        top: topGap,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth * kBubbleMaxWidthFraction,
            ),
            child: Semantics(
              container: true,
              excludeSemantics: true,
              button: failed,
              label: failed
                  ? 'You said ${message.text}. $kOutgoingNotSentText'
                  : 'You said ${message.text}, sending',
              onTap: failed ? () => onRetry(message.localId) : null,
              child: failed
                  ? AppInkWell(
                      borderRadius: BorderRadius.circular(
                        AppMessagesLayout.bubbleRadius,
                      ),
                      onTap: () => onRetry(message.localId),
                      child: column,
                    )
                  : column,
            ),
          ),
        ),
      ),
    );
  }
}
