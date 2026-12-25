import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pbc;
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../../communities/presentation/widgets/community_row.dart';
import '../../domain/compose_audience.dart';
import 'reply_audience_sheet.dart' show PostLabelRow;

/// "Choose audience" (`composer.md` §3): `Everyone`, then a "My
/// Communities" section with one row per community the caller is in (name,
/// "N members"). Picking one closes the sheet and returns it; dismissing
/// returns null. A bottom sheet on phones and desktop, like the "Who can
/// reply?" sheet. Every row is a `menuItem`, the chosen one marked selected
/// and with a check. On the tablet layout (600-1199 dp) it is a menu hung
/// from [anchor] (the audience pill) instead.
Future<ComposeAudience?> showAudienceSheet(
  BuildContext context, {
  required ComposeAudience selected,
  required List<pbc.Community> communities,
  BuildContext? anchor,
  VoidCallback? onLabel,
}) {
  return showAppSheet<ComposeAudience>(
    context: context,
    material: const MaterialSheetOptions(
      showDragHandle: true,
      isScrollControlled: true,
    ),
    onTablet: AppSheetOnTablet.menu,
    anchor: anchor,
    builder: (_) => AudienceSheet(
      selected: selected,
      communities: communities,
      onLabel: onLabel,
    ),
  );
}

class AudienceSheet extends StatelessWidget {
  const AudienceSheet({
    super.key,
    required this.selected,
    required this.communities,
    this.onLabel,
  });

  final ComposeAudience selected;
  final List<pbc.Community> communities;

  /// Opens the post's label instead; null: the way to it is elsewhere.
  final VoidCallback? onLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    Widget check() =>
        DzIcon(DzIcons.check, size: AppIconSize.lg, color: accent);
    // Title, Everyone, the section label, then the communities (at most 50).
    const fixed = 3;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        // The rows are `menuItem`s, which need a `menu` above them.
        child: Semantics(
          role: SemanticsRole.menu,
          explicitChildNodes: true,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: fixed + communities.length + (onLabel == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Choose audience',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                );
              }
              if (index == 1) {
                final isSelected = !selected.isCommunity;
                return SheetOptionRow(
                  icon: DzIcons.globe,
                  label: ComposeAudience.everyone.label,
                  selected: isSelected,
                  role: SemanticsRole.menuItem,
                  onTap: () =>
                      Navigator.of(context).pop(ComposeAudience.everyone),
                  trailing: isSelected ? check() : null,
                );
              }
              if (index == 2) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.xs,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'My communities',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              if (index == fixed + communities.length) {
                return PostLabelRow(
                  role: SemanticsRole.menuItem,
                  onTap: onLabel!,
                );
              }
              final community = communities[index - fixed];
              final isSelected = selected.communityId == community.communityId;
              return CommunityRow(
                key: ValueKey(community.communityId),
                community: community,
                role: SemanticsRole.menuItem,
                selected: isSelected,
                onTap: () =>
                    Navigator.of(context).pop(community.composeAudience),
                trailing: isSelected ? check() : null,
              );
            },
          ),
        ),
      ),
    );
  }
}
