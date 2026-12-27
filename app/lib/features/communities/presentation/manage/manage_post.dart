import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';

/// A post on a tab of Manage, read as a post: who wrote it and when, all of
/// it that is worth reading here, why it is here, and what to do with it.
class ManagePost extends StatelessWidget {
  const ManagePost({
    super.key,
    required this.author,
    required this.when,
    required this.spokenWhen,
    required this.text,
    required this.actions,
    this.facts = const [],
    this.why,
    this.onTap,
  });

  /// Null while it is read, and when the account is gone.
  final common.AuthorSnapshot? author;
  final String when;
  final String spokenWhen;
  final String text;

  /// What the post carries besides its text ("2 photos or videos").
  final List<String> facts;

  /// Why it is here ("Hidden by Meera: Rule 2, Show the page").
  final String? why;
  final Widget actions;
  final VoidCallback? onTap;

  static String nameOf(common.AuthorSnapshot? author) => switch (author) {
    null => 'Unavailable account',
    final a when a.displayName.isNotEmpty => a.displayName,
    final a when a.handle.isNotEmpty => '@${a.handle}',
    _ => 'Unavailable account',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = nameOf(author);
    final warning = context.appColors.warning;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: onTap != null,
            label: [
              name,
              if (spokenWhen.isNotEmpty) spokenWhen,
              if (text.isNotEmpty) text,
              ...facts,
              ?why,
            ].join(', '),
            excludeSemantics: true,
            onTap: onTap,
            child: AppInkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.smd,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.smd,
                  children: [
                    AppAvatar(url: author?.avatarUrl ?? '', name: name),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSpacing.xs,
                        children: [
                          Text.rich(
                            TextSpan(
                              text: name,
                              style: const TextStyle(
                                fontWeight: AppTypeTokens.weightUi,
                              ),
                              children: [
                                if (when.isNotEmpty)
                                  TextSpan(
                                    text: '  $when',
                                    style: TextStyle(
                                      color: muted,
                                      fontWeight: AppTypeTokens.weightBody,
                                    ),
                                  ),
                              ],
                            ),
                            style: theme.textTheme.bodyLarge,
                          ),
                          if (text.isNotEmpty)
                            Text(
                              text,
                              maxLines: 8,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge,
                            ),
                          if (facts.isNotEmpty)
                            Text(
                              facts.join(', '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          if (why case final why?)
                            Text.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: AppSpacing.xs,
                                      ),
                                      child: DzIcon(
                                        DzIcons.flag,
                                        size: 15,
                                        color: warning,
                                      ),
                                    ),
                                  ),
                                  TextSpan(text: why),
                                ],
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: warning,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            // Under the text, past the picture.
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.md + 40 + AppSpacing.smd,
              bottom: AppSpacing.xs,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: actions,
            ),
          ),
        ],
      ),
    );
  }
}
