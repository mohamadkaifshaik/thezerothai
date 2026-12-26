import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/network_type_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/settings/presentation/bloc/data_usage_cubit.dart';
import '../buttons/app_pill_button.dart';

/// Non-blocking bottom warning sheet shown while the device is actively on
/// mobile data and media prefetching is enabled (Data saver off).
///
/// Dismissing it hides the sheet for the current mobile-data session; switching
/// back to Wi-Fi and later returning to mobile data shows it again.
class MobileDataWarningSheet extends StatefulWidget {
  const MobileDataWarningSheet({
    super.key,
    required this.network,
    required this.onOpenDataUsage,
  });

  final NetworkTypeService network;
  final VoidCallback onOpenDataUsage;

  @override
  State<MobileDataWarningSheet> createState() => _MobileDataWarningSheetState();
}

class _MobileDataWarningSheetState extends State<MobileDataWarningSheet> {
  bool _dismissed = false;
  bool _wasMobile = false;
  StreamSubscription<bool>? _meteredSub;
  StreamSubscription<bool>? _onlineSub;

  @override
  void initState() {
    super.initState();
    _wasMobile = widget.network.isMobileDataActive;
    _subscribe(widget.network);
  }

  @override
  void didUpdateWidget(MobileDataWarningSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.network != widget.network) {
      unawaited(_meteredSub?.cancel());
      unawaited(_onlineSub?.cancel());
      _wasMobile = widget.network.isMobileDataActive;
      _subscribe(widget.network);
    }
  }

  void _subscribe(NetworkTypeService network) {
    _meteredSub = network.meteredChanges.listen((_) => _onNetworkChanged());
    _onlineSub = network.onlineChanges.listen((_) => _onNetworkChanged());
  }

  void _onNetworkChanged() {
    if (!mounted) return;
    final mobile = widget.network.isMobileDataActive;
    if (!mobile && _wasMobile) {
      _dismissed = false;
    }
    _wasMobile = mobile;
    setState(() {});
  }

  void _dismiss() {
    if (!_dismissed && mounted) setState(() => _dismissed = true);
  }

  @override
  void dispose() {
    unawaited(_meteredSub?.cancel());
    unawaited(_onlineSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loaded = context.select<DataUsageCubit?, bool>(
      (c) => c?.state.loaded ?? false,
    );
    final dataSaver = context.select<DataUsageCubit?, bool>(
      (c) => c?.state.dataSaver ?? false,
    );
    final metered = context.select<DataUsageCubit?, bool>(
      (c) => c?.state.metered ?? false,
    );
    final activeMobile =
        widget.network.isMobileDataActive && metered && widget.network.online;
    final visible = loaded && !dataSaver && activeMobile && !_dismissed;

    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced ? Duration.zero : AppMotion.expoOutShort;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Align(
      alignment: Alignment.bottomCenter,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 1.2),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            child: !visible
                ? const SizedBox.shrink()
                : SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.sm,
                        0,
                        AppSpacing.sm,
                        AppSpacing.sm,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: GestureDetector(
                          onVerticalDragEnd: (details) {
                            if ((details.primaryVelocity ?? 0) > 150) {
                              _dismiss();
                            }
                          },
                          child: Semantics(
                            container: true,
                            liveRegion: true,
                            label: 'Using mobile data. Media preloads while scrolling to avoid buffering.',
                            child: Material(
                              key: const ValueKey('mobile-data-warning-sheet'),
                              color: colors.surfaceContainerHigh,
                              elevation: 6,
                              shadowColor: colors.shadow.withValues(
                                alpha: 0.25,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.field,
                                ),
                                side: BorderSide(
                                  color: colors.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.md,
                                  AppSpacing.sm,
                                  AppSpacing.md,
                                  AppSpacing.sm,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 4,
                                      margin: const EdgeInsets.only(
                                        bottom: AppSpacing.sm,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.onSurfaceVariant
                                            .withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                      ),
                                    ),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: colors.secondaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.thumb,
                                            ),
                                          ),
                                          child: DzIcon(
                                            DzIcons.poll,
                                            size: 20,
                                            color: colors.onSecondaryContainer,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.smd),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'Using mobile data',
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Media preloads while scrolling to avoid buffering. Turn on Data saver in Settings to reduce usage.',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Dismiss',
                                          onPressed: _dismiss,
                                          visualDensity: VisualDensity.compact,
                                          icon: DzIcon(
                                            DzIcons.close,
                                            size: 18,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        AppPillButton(
                                          label: 'Data settings',
                                          variant: AppButtonVariant.text,
                                          onPressed: () {
                                            _dismiss();
                                            widget.onOpenDataUsage();
                                          },
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        AppPillButton(
                                          label: 'Got it',
                                          variant: AppButtonVariant.outline,
                                          onPressed: _dismiss,
                                        ),
                                      ],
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
        ),
      ),
    );
  }
}
