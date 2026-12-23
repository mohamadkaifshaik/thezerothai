import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../shared/widgets/primitives/layout/settings_phone_style.dart';
import '../../../media/domain/image_size_plan.dart';
import '../../data/device_storage_usage.dart';
import '../../domain/data_usage.dart';
import '../bloc/data_usage_cubit.dart';
import '../data_usage_messages.dart';
import 'unsent_posts_row.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

class DataUsagePhone extends StatelessWidget {
  const DataUsagePhone({super.key, required this.onBack, this.onOpenDrafts});

  final VoidCallback onBack;
  final VoidCallback? onOpenDrafts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = SettingsPhoneStyle.isDark(context);
    final background = SettingsPhoneStyle.background(context);
    final ink = SettingsPhoneStyle.ink(context);
    final cubit = context.read<DataUsageCubit>();
    final state = context.watch<DataUsageCubit>().state;
    final header = AppTopBar.of(
      context,
      style: AppTopBarStyle.back,
      title: kDataUsageTitle,
      onBack: onBack,
      titleStyle: _text(
        ink,
        22,
        27,
        FontWeight.w800,
      ).copyWith(letterSpacing: -0.4),
    );
    return Scaffold(
      backgroundColor: background,
      appBar: PreferredSize(
        preferredSize: header.preferredSize,
        child: Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              surface: background,
              onSurface: ink,
              outlineVariant: AppPostDetail.rule(context),
            ),
          ),
          child: header,
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _DataSaverCard(
              value: state.dataSaver,
              onPressed: state.loaded
                  ? () => cubit.setDataSaver(!state.dataSaver)
                  : null,
            ),
            const _SectionLabel('IMAGE QUALITY'),
            DecoratedBox(
              decoration: _card(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _QualityRow(
                      title: 'Images in feeds',
                      subtitle: 'Opening a post still loads the full image.',
                      highQuality: state.feedMayLoadFull,
                      onSmaller: state.loaded
                          ? () => cubit.setImages(HighQualityImages.never)
                          : null,
                      onHighQuality: state.loaded && !state.dataSaver
                          ? () =>
                                cubit.setImages(HighQualityImages.mobileAndWifi)
                          : null,
                    ),
                    _QualityRow(
                      title: 'Photos you upload',
                      subtitle:
                          'When smaller, photos are sent at a smaller size.',
                      highQuality: state.uploadQuality == ImageQuality.high,
                      onSmaller: state.loaded
                          ? () => cubit.setUploads(HighQualityUploads.smaller)
                          : null,
                      onHighQuality: state.loaded
                          ? () => cubit.setUploads(
                              HighQualityUploads.mobileAndWifi,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            const _SectionLabel('AUTOPLAY'),
            DecoratedBox(
              decoration: _card(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _SegmentRow(
                  title: kAutoplayTitle,
                  subtitle: state.dataSaver
                      ? kAutoplayOffByDataSaver
                      : kAutoplayNote,
                  segments: [
                    for (final v in AutoplayMedia.values)
                      (
                        label: v.label,
                        // Data saver stops autoplay whatever is chosen.
                        selected: state.dataSaver
                            ? v == AutoplayMedia.never
                            : state.autoplay == v,
                        onPressed: state.loaded && !state.dataSaver
                            ? () => cubit.setAutoplay(v)
                            : null,
                      ),
                  ],
                ),
              ),
            ),
            const _SectionLabel('ON THIS DEVICE'),
            _StorageCard(storage: cubit.deviceStorage),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed:
                  onOpenDrafts ?? () => confirmDeleteUnsentPosts(context),
              style: OutlinedButton.styleFrom(
                backgroundColor: SettingsPhoneStyle.card(context),
                foregroundColor: dark
                    ? theme.colorScheme.error
                    : AppPalette.danger,
                alignment: AlignmentDirectional.centerStart,
                minimumSize: const Size(0, 49),
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 14,
                ),
                side: BorderSide(
                  color: dark
                      ? theme.colorScheme.outline
                      : AppPalette.settingsSignOutBorder,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: SettingsPhoneStyle.radius,
                ),
                textStyle: _text(ink, 15, 19, FontWeight.w700),
              ),
              child: const Text(kUnsentPostsRowTitle),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataSaverCard extends StatelessWidget {
  const _DataSaverCard({required this.value, this.onPressed});

  final bool value;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = SettingsPhoneStyle.isDark(context);
    final ink = value ? AppPalette.white : SettingsPhoneStyle.ink(context);
    final muted = value
        ? AppPalette.mutedOnDark
        : SettingsPhoneStyle.muted(context);
    final track = value ? AppPalette.tealElectric : muted;
    final fill = value
        ? track
        : dark
        ? theme.colorScheme.surfaceContainerHighest
        : AppPalette.lightContainerHigh;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        color: value ? AppPalette.navy : SettingsPhoneStyle.card(context),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kDataSaverTitle,
                    style: _text(ink, 18, 21, FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value
                        ? 'Feeds load smaller images and nothing is loaded ahead. GIFs only play when you tap them.'
                        : 'Use less mobile data. Turn on when you’re on a tight plan.',
                    style: _text(muted, 14, 20),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Semantics(
              label: kDataSaverTitle,
              toggled: value,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onPressed,
                  borderRadius: BorderRadius.circular(AppRadius.panel),
                  child: SizedBox(
                    width: 52,
                    height: 44,
                    child: Center(
                      child: Container(
                        width: 50,
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        alignment: value
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        decoration: BoxDecoration(
                          color: fill,
                          border: Border.all(color: track, width: 2),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: value ? AppPalette.navy : muted,
                          ),
                          child: const SizedBox.square(dimension: 20),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 22, 8, 10),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: _text(
          _sectionInk(context),
          12,
          15,
          FontWeight.w700,
        ).copyWith(letterSpacing: 2.5),
      ),
    ),
  );
}

class _QualityRow extends StatelessWidget {
  const _QualityRow({
    required this.title,
    required this.subtitle,
    required this.highQuality,
    this.onSmaller,
    this.onHighQuality,
  });

  final String title;
  final String subtitle;
  final bool highQuality;
  final VoidCallback? onSmaller;
  final VoidCallback? onHighQuality;

  @override
  Widget build(BuildContext context) => _SegmentRow(
    title: title,
    subtitle: subtitle,
    segments: [
      (label: 'Smaller', selected: !highQuality, onPressed: onSmaller),
      (label: 'High quality', selected: highQuality, onPressed: onHighQuality),
    ],
  );
}

/// One segment of a [_SegmentRow]: its label, whether it is the current
/// choice, and its action (null when it cannot be chosen now).
typedef _Segment = ({String label, bool selected, VoidCallback? onPressed});

/// A titled row of mutually exclusive choices on a track (two or three).
class _SegmentRow extends StatelessWidget {
  const _SegmentRow({
    required this.title,
    required this.subtitle,
    required this.segments,
  });

  final String title;
  final String subtitle;
  final List<_Segment> segments;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = SettingsPhoneStyle.isDark(context);
    final ink = SettingsPhoneStyle.ink(context);
    final muted = SettingsPhoneStyle.muted(context);
    final selectedFill = dark ? colors.surfaceContainerHigh : AppPalette.white;
    final segmentRadius = BorderRadius.circular(AppRadius.field);

    Widget segment(String title, bool selected, VoidCallback? onPressed) {
      final label = selected ? ink : muted;
      return Expanded(
        child: Semantics(
          checked: selected,
          inMutuallyExclusiveGroup: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: segmentRadius,
              boxShadow: [
                if (selected && !dark)
                  const BoxShadow(
                    color: AppShadows.navy12,
                    offset: Offset(0, 1),
                    blurRadius: 4,
                  ),
              ],
            ),
            child: AppTapArea(
              child: TextButton(
                onPressed: onPressed,
                style: TextButton.styleFrom(
                  backgroundColor: selected ? selectedFill : Colors.transparent,
                  disabledBackgroundColor: selected
                      ? selectedFill
                      : Colors.transparent,
                  foregroundColor: label,
                  disabledForegroundColor: selected || dark
                      ? label
                      : AppPalette.mutedOnDark,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: segmentRadius),
                  textStyle: _text(ink, 13, 16, FontWeight.w700),
                ),
                child: Text(title, textAlign: TextAlign.center),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: _text(ink, 16, 20, FontWeight.w700)),
          const SizedBox(height: 2),
          Text(subtitle, style: _text(muted, 13, 16)),
          const SizedBox(height: 10),
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: title,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.cardSmall),
                color: dark
                    ? colors.surfaceContainerHighest
                    : AppPalette.segmentedTrackLight,
              ),
              child: Row(
                children: [
                  for (final (i, s) in segments.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    segment(s.label, s.selected, s.onPressed),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageCard extends StatefulWidget {
  const _StorageCard({this.storage});

  final DeviceStorageUsage? storage;

  @override
  State<_StorageCard> createState() => _StorageCardState();
}

class _StorageCardState extends State<_StorageCard> {
  late Future<DeviceStorageBytes>? _usage = widget.storage?.read();
  bool _clearing = false;

  Future<void> _clear() async {
    if (_clearing) return;
    final storage = widget.storage!;
    setState(() => _clearing = true);
    try {
      await storage.clearImages();
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not clear the image cache. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _clearing = false;
          _usage = storage.read();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = SettingsPhoneStyle.isDark(context);
    final ink = SettingsPhoneStyle.ink(context);
    final muted = SettingsPhoneStyle.muted(context);
    return FutureBuilder<DeviceStorageBytes>(
      future: _usage,
      builder: (context, snapshot) {
        final usage = snapshot.hasError ? null : snapshot.data;
        final images = usage?.images ?? 0;
        final messages = usage?.messages ?? 0;
        final total = images + messages;
        // Keep both categories on a stable scale when clearing the cache.
        // Grow the scale if actual usage exceeds the artboard's range.
        final scale = math.max(410000000, total);
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: _card(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Storage used',
                      style: _text(ink, 14, 17, FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    usage == null ? '—' : _sizeLabel(total),
                    style: _text(muted, 14, 17),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 10,
                  child: ColoredBox(
                    color: dark
                        ? theme.colorScheme.surfaceContainerHighest
                        : AppPalette.lightContainerHigh,
                    child: LayoutBuilder(
                      builder: (context, constraints) => Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: constraints.maxWidth * images / scale,
                            child: const ColoredBox(color: AppPalette.teal),
                          ),
                          SizedBox(
                            width: constraints.maxWidth * messages / scale,
                            child: ColoredBox(color: ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  for (final (name, bytes) in [
                    ('Images', images),
                    ('Messages', messages),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: _sectionInk(context),
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 5),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$name ${usage == null ? '—' : _sizeLabel(bytes)}',
                            style: _text(_sectionInk(context), 12, 16),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              AppTapArea(
                child: OutlinedButton(
                  onPressed: widget.storage == null || _clearing
                      ? null
                      : _clear,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(0, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide(
                      color: dark
                          ? theme.colorScheme.outline
                          : AppPalette.uiBorderOnLight,
                    ),
                    textStyle: _text(ink, 14, 17, FontWeight.w700),
                  ),
                  child: const Text(
                    'Clear image cache',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

BoxDecoration _card(BuildContext context) => BoxDecoration(
  color: SettingsPhoneStyle.card(context),
  borderRadius: SettingsPhoneStyle.radius,
  boxShadow: [
    if (!SettingsPhoneStyle.isDark(context))
      const BoxShadow(
        color: AppShadows.navy5,
        offset: Offset(0, 2),
        blurRadius: 10,
      ),
  ],
);

Color _sectionInk(BuildContext context) => SettingsPhoneStyle.isDark(context)
    ? SettingsPhoneStyle.ink(context)
    : AppPalette.text2;

String _sizeLabel(int bytes) {
  if (bytes == 0) return '0 MB';
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000000) return '${(bytes / 1000).toStringAsFixed(1)} KB';
  if (bytes < 1000000000) return '${(bytes / 1000000).toStringAsFixed(0)} MB';
  return '${(bytes / 1000000000).toStringAsFixed(1)} GB';
}

TextStyle _text(
  Color color,
  double size,
  double lineHeight, [
  FontWeight weight = FontWeight.w400,
]) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  color: color,
);
