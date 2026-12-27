import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_icon_disc.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// A foreground alert shown at the top of the screen when a direct-message or
/// social push arrives for content the user is not currently viewing.
@immutable
class ForegroundMessageAlert {
  const ForegroundMessageAlert({
    this.conversationId = '',
    required this.id,
    this.senderName = '',
    this.title,
    this.subtitle,
    this.route,
    this.icon,
  });

  final String conversationId;

  /// Monotonic id so two consecutive pushes for the same target still reset
  /// the auto-dismiss timer.
  final int id;

  /// Cached peer display name for DMs, or empty when unknown.
  final String senderName;

  /// Optional custom title (used by social activity alerts).
  final String? title;

  /// Optional custom subtitle (used by social activity alerts).
  final String? subtitle;

  /// Optional deep-link route (used by social activity alerts).
  final String? route;

  /// Optional leading icon (defaults to chat bubble for DMs).
  final DzIconData? icon;
}

/// Tappable top banner for foreground direct-message and social pushes.
///
/// Auto-dismisses after [autoDismissAfter] and supports swipe-up or close tap.
/// Never carries unencrypted direct-message text.
class ForegroundMessageBanner extends StatefulWidget {
  const ForegroundMessageBanner({
    super.key,
    required this.alert,
    required this.onOpen,
    this.onOpenRoute,
    required this.onDismiss,
    this.autoDismissAfter = const Duration(seconds: 4),
  });

  final ValueListenable<ForegroundMessageAlert?> alert;
  final void Function(String conversationId) onOpen;
  final void Function(String route)? onOpenRoute;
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
    final title =
        current.title ??
        (current.senderName.trim().isNotEmpty
            ? current.senderName.trim()
            : 'New message');
    final subtitle =
        current.subtitle ??
        (current.senderName.trim().isNotEmpty
            ? 'New message'
            : 'Tap to open conversation');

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
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.smd,
                AppSpacing.sm,
                AppSpacing.smd,
                0,
              ),
              child: Dismissible(
                key: ValueKey('fg-msg-banner-${current.id}'),
                direction: DismissDirection.up,
                onDismissed: (_) => widget.onDismiss(),
                child: Material(
                  elevation: 6,
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppRadius.field),
                  clipBehavior: Clip.antiAlias,
                  child: AppInkWell(
                    borderRadius: BorderRadius.circular(AppRadius.field),
                    key: const ValueKey('foreground-message-banner'),
                    onTap: () {
                      final route = current.route;
                      final convId = current.conversationId;
                      widget.onDismiss();
                      if (route != null &&
                          route.isNotEmpty &&
                          widget.onOpenRoute != null) {
                        widget.onOpenRoute!(route);
                      } else if (convId.isNotEmpty) {
                        widget.onOpen(convId);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: AppSpacing.smd,
                      ),
                      child: Row(
                        children: [
                          AppIconDisc(
                            icon: current.icon ?? DzIcons.mail,
                            size: 36,
                            iconSize: 18,
                          ),
                          const SizedBox(width: AppSpacing.smd),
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
                                    fontWeight: AppTypeTokens.weightLabel,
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
                          // No AppIconButton: the banner lies above the pages, where a
                          // tooltip has no Overlay.
                          Semantics(
                            label: 'Dismiss',
                            button: true,
                            child: IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const DzIcon(DzIcons.close, size: 18),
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
