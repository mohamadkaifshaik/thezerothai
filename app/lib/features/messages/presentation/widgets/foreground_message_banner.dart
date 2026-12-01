import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// A foreground direct-message alert shown at the top of the screen when a push
/// arrives for a conversation the user is not currently viewing.
@immutable
class ForegroundMessageAlert {
  const ForegroundMessageAlert({
    required this.conversationId,
    required this.id,
    this.senderName = '',
  });

  final String conversationId;

  /// Monotonic id so two consecutive pushes for the same conversation still
  /// reset the auto-dismiss timer.
  final int id;

  /// Cached peer display name, or empty when unknown (falls back to generic copy).
  final String senderName;
}

/// WhatsApp-style tappable top banner for foreground direct-message pushes.
///
/// Auto-dismisses after [autoDismissAfter] and supports swipe-up or close tap.
/// Never carries unencrypted message text.
class ForegroundMessageBanner extends StatefulWidget {
  const ForegroundMessageBanner({
    super.key,
    required this.alert,
    required this.onOpen,
    required this.onDismiss,
    this.autoDismissAfter = const Duration(seconds: 4),
  });

  final ValueListenable<ForegroundMessageAlert?> alert;
  final void Function(String conversationId) onOpen;
  final VoidCallback onDismiss;
  final Duration autoDismissAfter;

  @override
  State<ForegroundMessageBanner> createState() =>
      _ForegroundMessageBannerState();
}

class _ForegroundMessageBannerState extends State<ForegroundMessageBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.alert.addListener(_onAlert);
    _scheduleIfNeeded();
  }

  @override
  void didUpdateWidget(ForegroundMessageBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alert != widget.alert) {
      oldWidget.alert.removeListener(_onAlert);
      widget.alert.addListener(_onAlert);
      _scheduleIfNeeded();
    }
  }

  @override
  void dispose() {
    widget.alert.removeListener(_onAlert);
    _timer?.cancel();
    super.dispose();
  }

  void _onAlert() {
    _scheduleIfNeeded();
    if (mounted) setState(() {});
  }

  void _scheduleIfNeeded() {
    _timer?.cancel();
    _timer = null;
    if (widget.alert.value != null) {
      _timer = Timer(widget.autoDismissAfter, () {
        if (mounted) widget.onDismiss();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.alert.value;
    if (current == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = current.senderName.trim().isNotEmpty
        ? current.senderName.trim()
        : 'New message';
    final subtitle = current.senderName.trim().isNotEmpty
        ? 'New message'
        : 'Tap to open conversation';

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Dismissible(
                key: ValueKey('fg-msg-banner-${current.id}'),
                direction: DismissDirection.up,
                onDismissed: (_) => widget.onDismiss(),
                child: Material(
                  elevation: 6,
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const ValueKey('foreground-message-banner'),
                    onTap: () {
                      final convId = current.conversationId;
                      widget.onDismiss();
                      widget.onOpen(convId);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: colors.primaryContainer,
                            foregroundColor: colors.onPrimaryContainer,
                            child: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Semantics(
                            label: 'Dismiss',
                            button: true,
                            child: IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: widget.onDismiss,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
