import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/layout/app_form_column.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../domain/data_usage.dart';
import 'bloc/data_usage_cubit.dart';
import 'data_usage_messages.dart';
import 'settings_up.dart';
import 'widgets/device_storage_card.dart';
import 'widgets/speech_settings_row.dart';

/// Settings > Data usage (`/settings/data-usage`): Data saver, three choices
/// (photos in feeds, uploads, autoplay) and what is stored on the device.
/// Device-level, 0 RPCs; each choice applies at once. Needs a
/// [DataUsageCubit] above it.
class DataUsageScreen extends StatelessWidget {
  const DataUsageScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppPageBar(
      title: kDataUsageTitle,
      onBack: () => leaveSettingsLeaf(context, AppRouter.dataUsagePath),
    ),
    body: SafeArea(bottom: false, child: AppFormColumn(child: const _Body())),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// A new storage card reads the sizes again.
  int _storage = 0;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<DataUsageCubit>();
    final state = context.watch<DataUsageCubit>().state;
    final saver = state.dataSaver;
    Widget choice(
      String title,
      String note,
      DataUse chosen,
      ValueChanged<DataUse> onChanged,
    ) => _Choice(
      title: title,
      note: note,
      // Data saver holds Always at On Wi-Fi; the choice itself is kept, and
      // comes back when Data saver is turned off.
      chosen: chosen.saving(on: saver),
      isEnabled: (value) => !(saver && value == DataUse.always),
      onChanged: state.loaded ? onChanged : null,
    );
    final storage = cubit.deviceStorage;
    return ListView(
      padding:
          const EdgeInsets.only(top: AppSpacing.md) +
          shellBottomInsets(context),
      children: [
        SettingsGroup(
          rows: [
            SettingsRow(
              icon: DzIcons.download,
              title: kDataSaverTitle,
              subtitle: kDataSaverSubtitle,
              toggled: saver,
              onTap: state.loaded ? () => cubit.setDataSaver(!saver) : null,
            ),
          ],
        ),
        SettingsGroup(
          icons: false,
          rows: [
            choice(
              kHighQualityImagesTitle,
              kHighQualityImagesNote,
              state.images,
              cubit.setImages,
            ),
            choice(
              kHighQualityUploadsTitle,
              kHighQualityUploadsNote,
              state.uploads,
              cubit.setUploads,
            ),
            choice(
              kAutoplayTitle,
              kAutoplayNote,
              state.autoplay,
              cubit.setAutoplay,
            ),
          ],
        ),
        if (!cubit.canDistinguishNetwork)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
            child: Text(
              kDataUsageWebNote,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (storage != null)
          DeviceStorageCard(key: ValueKey(_storage), storage: storage),
        SpeechSettingsRow(onChanged: () => setState(() => _storage++)),
      ],
    );
  }
}

/// One setting with its three choices under it.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.note,
    required this.chosen,
    required this.isEnabled,
    required this.onChanged,
  });

  final String title;
  final String note;
  final DataUse chosen;
  final bool Function(DataUse value) isEnabled;
  final ValueChanged<DataUse>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: AppTypeTokens.weightLabel,
            ),
          ),
          Text(
            note,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: AppTypeTokens.weightBody,
            ),
          ),
          const SizedBox(height: 10),
          AppSegmentedChoice<DataUse>(
            label: title,
            choices: [for (final value in DataUse.values) (value, value.label)],
            selected: chosen,
            isEnabled: isEnabled,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
