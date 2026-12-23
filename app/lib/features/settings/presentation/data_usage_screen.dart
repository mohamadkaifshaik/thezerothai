import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../posts/domain/composer_draft.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../domain/data_usage.dart';
import 'bloc/data_usage_cubit.dart';
import 'data_usage_messages.dart';
import 'settings_up.dart';
import 'widgets/data_usage_phone.dart';
import 'widgets/settings_choice_row.dart';
import 'widgets/unsent_posts_row.dart';

/// Settings > Data usage (`/settings/data-usage`): Data saver, High-quality
/// images and High-quality uploads. Device-level, 0 RPCs; each choice applies
/// at once. Needs a [DataUsageCubit] above it.
class DataUsageScreen extends StatelessWidget {
  const DataUsageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
      final draftsEnabled = isFeatureEnabled(context, kFeatureDrafts);
      final postsEnabled = isFeatureEnabled(context, kFeaturePosts);
      final phone = DataUsagePhone(
        onBack: () => context.canPop()
            ? context.pop()
            : context.go(AppRouter.settingsPath),
        onOpenDrafts: draftsEnabled && postsEnabled
            ? () => context.push<void>(AppRouter.draftsPath)
            : null,
      );
      return draftsEnabled && postsEnabled
          ? phone
          : UnsentPostsScope(child: phone);
    }
    return Scaffold(
      appBar: AppPageBar(
        title: kDataUsageTitle,
        onBack: () => leaveSettingsLeaf(context, AppRouter.dataUsagePath),
      ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
            child: const _DataUsageWideBody(),
          ),
        ),
      ),
    );
  }
}

class _DataUsageWideBody extends StatelessWidget {
  const _DataUsageWideBody();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<DataUsageCubit>();
    final dataSaver = context.select((DataUsageCubit c) => c.state.dataSaver);
    final images = context.select((DataUsageCubit c) => c.state.images);
    final uploads = context.select((DataUsageCubit c) => c.state.uploads);
    final autoplay = context.select((DataUsageCubit c) => c.state.autoplay);
    final loaded = context.select((DataUsageCubit c) => c.state.loaded);
    final theme = Theme.of(context);
    final saver = SettingsRow(
      icon: Icons.data_saver_on_outlined,
      title: kDataSaverTitle,
      subtitle: kDataSaverSubtitle,
      subtitleMaxLines: 4,
      toggled: dataSaver,
      onTap: loaded ? () => cubit.setDataSaver(!dataSaver) : null,
    );
    return ListView(
      padding: EdgeInsets.only(
        top: AppSpacing.md,
        bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        SettingsGroup(
          rows: [
            saver,
            SettingsChoiceRow<HighQualityImages>(
              icon: Icons.high_quality_outlined,
              title: kHighQualityImagesTitle,
              selected: images,
              note: dataSaver ? kHighQualityImagesOffByDataSaver : null,
              choices: [
                for (final v in HighQualityImages.values)
                  SettingsChoice(v, v.label),
              ],
              onSelected: loaded ? cubit.setImages : null,
            ),
            SettingsChoiceRow<HighQualityUploads>(
              icon: Icons.cloud_upload_outlined,
              title: kHighQualityUploadsTitle,
              selected: uploads,
              note: kHighQualityUploadsNote,
              choices: [
                for (final v in HighQualityUploads.values)
                  SettingsChoice(v, v.label),
              ],
              onSelected: loaded ? cubit.setUploads : null,
            ),
            SettingsChoiceRow<AutoplayMedia>(
              icon: Icons.play_circle_outline,
              title: kAutoplayTitle,
              selected: autoplay,
              note: dataSaver ? kAutoplayOffByDataSaver : kAutoplayNote,
              choices: [
                for (final v in AutoplayMedia.values)
                  SettingsChoice(v, v.label),
              ],
              onSelected: loaded ? cubit.setAutoplay : null,
            ),
          ],
        ),
        if (!cubit.canDistinguishNetwork)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              kDataUsageWebNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
