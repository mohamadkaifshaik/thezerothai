import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../data/device_storage_usage.dart';
import '../data_usage_messages.dart';

/// What the app keeps on this device, photos beside messages (and what the
/// speech features downloaded, once there is any), and the way to free the
/// photos (they load again when they are looked at).
class DeviceStorageCard extends StatefulWidget {
  const DeviceStorageCard({super.key, required this.storage});

  final DeviceStorageUsage storage;

  @override
  State<DeviceStorageCard> createState() => _DeviceStorageCardState();
}

class _DeviceStorageCardState extends State<DeviceStorageCard> {
  late Future<DeviceStorageBytes> _usage = widget.storage.read();
  bool _clearing = false;

  Future<void> _clear() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    try {
      await widget.storage.clearImages();
    } on Exception {
      if (mounted) showAppSnack(context, kStorageClearFailed);
    } finally {
      if (mounted) {
        setState(() {
          _clearing = false;
          _usage = widget.storage.read();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = theme.textTheme.bodyLarge;
    return FutureBuilder<DeviceStorageBytes>(
      future: _usage,
      builder: (context, snapshot) {
        final usage = snapshot.hasError ? null : snapshot.data;
        final parts = [
          ('Photos', usage?.images, context.appColors.accentText),
          ('Messages', usage?.messages, colors.onSurface),
          if ((usage?.speech ?? 0) > 0)
            ('Speech', usage?.speech, colors.onSurfaceVariant),
        ];
        String size(int? bytes) => bytes == null ? '\u2014' : _sizeLabel(bytes);
        final total = usage == null
            ? null
            : usage.images + usage.messages + usage.speech;
        return SettingsGroup(
          icons: false,
          rows: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: AppSpacing.sm,
                    children: [
                      Expanded(
                        child: Text(
                          kStorageTitle,
                          style: title?.copyWith(
                            fontWeight: AppTypeTokens.weightLabel,
                          ),
                        ),
                      ),
                      Text(
                        size(total),
                        style: title?.copyWith(
                          fontWeight: AppTypeTokens.weightUi,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.smd),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: ColoredBox(
                      color: colors.surfaceContainerHigh,
                      child: SizedBox(
                        height: 12,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 2,
                          children: [
                            for (final (_, bytes, color) in parts)
                              if (bytes != null && bytes > 0)
                                Expanded(
                                  // At least a sliver of the smaller one.
                                  flex: (bytes * 1000 ~/ total!).clamp(8, 1000),
                                  child: ColoredBox(color: color),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: 4,
                    children: [
                      for (final (name, bytes, color) in parts)
                        Text.rich(
                          TextSpan(
                            children: [
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  margin: const EdgeInsetsDirectional.only(
                                    end: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                              TextSpan(text: '$name ${size(bytes)}'),
                            ],
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // As wide as its words where the window has room.
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width:
                          MediaQuery.sizeOf(context).width <
                              AppBreakpoints.mobile
                          ? double.infinity
                          : null,
                      child: AppPillButton(
                        label: usage == null
                            ? 'Clear photos'
                            : storageClearLabel(size(usage.images)),
                        variant: AppButtonVariant.outline,
                        onPressed: _clearing || (usage?.images ?? 1) == 0
                            ? null
                            : _clear,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

String _sizeLabel(int bytes) {
  if (bytes == 0) return '0 MB';
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000000) return '${(bytes / 1000).toStringAsFixed(1)} KB';
  if (bytes < 1000000000) return '${(bytes / 1000000).toStringAsFixed(0)} MB';
  return '${(bytes / 1000000000).toStringAsFixed(1)} GB';
}
