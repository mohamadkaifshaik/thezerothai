import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../display/app_icon_disc.dart';
import '../display/app_note.dart';
import '../feedback/app_spinner.dart';

/// Where something stands, at the top of its page: an icon on a disc, a
/// [title] and a line under it, on a tint. Announced as it changes.
class AppStatusCard extends StatelessWidget {
  const AppStatusCard({
    super.key,
    required this.icon,
    required this.title,
    this.message = '',
    this.busy = false,
    this.tone = AppNoteTone.info,
  });

  final DzIconData icon;
  final String title;

  /// Empty: only the title.
  final String message;

  /// A spinner in place of the icon.
  final bool busy;

  /// The tint and the disc.
  final AppNoteTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (fill, ink) = tone.colors(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            spacing: 14,
            children: [
              if (busy)
                const SizedBox.square(
                  dimension: 48,
                  child: Center(child: AppSpinner(size: AppIconSize.xl)),
                )
              else
                AppIconDisc(
                  icon: icon,
                  size: 48,
                  fill: ink,
                  ink: colors.surface,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.dzHeading(theme)),
                    if (message.isNotEmpty)
                      Text(
                        message,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: context.appColors.text2,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
