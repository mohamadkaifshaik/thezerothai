import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../user/verified_badge.dart';
import '../display/app_avatar.dart';
import 'app_surface.dart';

/// The signed-in user's card at the top of the [AppSideColumn].
class AppSideProfile {
  const AppSideProfile({
    required this.displayName,
    required this.handle,
    required this.avatarUrl,
    required this.onTap,
    this.verified = false,
    this.subscriptionVerified = false,
  });

  final String displayName;

  /// Without the leading `@`.
  final String handle;
  final String avatarUrl;
  final VoidCallback onTap;

  /// The own profile's `verified` (a brand's tick).
  final bool verified;

  /// The own profile's `subscriptionVerified` (a subscriber's tick).
  final bool subscriptionVerified;
}

/// One quick link in the [AppSideColumn]; only for destinations that exist.
class AppSideLink {
  const AppSideLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// The right-hand column of the desktop shell: the viewer's own [profile] card
/// (omitted when null: nothing is fetched here), the [sections] a feature
/// adds, and a list of [links]. Purely presentational: it reads no state and
/// makes no call; the caller passes what is already loaded. Scrolls when it
/// does not fit.
class AppSideColumn extends StatelessWidget {
  const AppSideColumn({
    super.key,
    this.header,
    this.profile,
    this.sections = const [],
    required this.links,
  });

  /// A widget above everything else: the search pill. Presentational
  /// like the rest; its own gating is the caller's (null draws nothing).
  final Widget? header;

  final AppSideProfile? profile;

  /// Self-contained cards between the profile card and the links, top to
  /// bottom ("You might like" today; W4 adds "Talked about today"). Each one owns
  /// its data, its gating and its bottom margin (the `AppSpacing.md` gap), and
  /// hides itself when it has nothing to show, so an empty section leaves no
  /// gap.
  final List<Widget> sections;
  final List<AppSideLink> links;

  @override
  Widget build(BuildContext context) {
    final card = profile;
    return SingleChildScrollView(
      primary: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) ...[
            header!,
            const SizedBox(height: AppSpacing.md),
          ],
          if (card != null) ...[
            AppSideProfileCard(profile: card),
            const SizedBox(height: AppSpacing.md),
          ],
          ...sections,
          if (links.isNotEmpty) AppSideLinks(links: links),
        ],
      ),
    );
  }
}

/// The signed-in user's card of the [AppSideColumn] and of the tablet
/// context pane: avatar, name (with your own verified tick after it) and
/// handle, opening [AppSideProfile.onTap]. Without a display name the tick
/// follows the handle. A tap on the tick opens its sheet, not the profile.
class AppSideProfileCard extends StatelessWidget {
  const AppSideProfileCard({super.key, required this.profile});

  final AppSideProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = profile.displayName.trim();
    final handle = '@${profile.handle}';
    final tick = verifiedKindOf(
      brand: profile.verified,
      subscriber: profile.subscriptionVerified,
    );
    // The card speaks one label: the tick's right after the name (the
    // handle when there is no name), once.
    final spokenTick = tick == null ? '' : ', ${tick.label}';
    // The first line ellipsizes; the tick after it never does.
    Widget withTick(Text line) => tick == null
        ? line
        : Row(
            children: [
              Flexible(child: line),
              const SizedBox(width: AppSpacing.xs),
              VerifiedBadge(kind: tick),
            ],
          );
    final handleLine = Text(
      handle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
    return AppSurface(
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        label: name.isEmpty
            ? 'Your profile, $handle$spokenTick'
            : 'Your profile, $name$spokenTick, $handle',
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: profile.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    AppAvatar(
                      url: profile.avatarUrl,
                      radius: AppSpacing.lg,
                      name: profile.displayName.isEmpty
                          ? profile.handle
                          : profile.displayName,
                    ),
                    const SizedBox(width: AppSpacing.sm + AppSpacing.xs),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (name.isNotEmpty)
                            withTick(
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          if (name.isEmpty)
                            withTick(handleLine)
                          else
                            handleLine,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The quick links of the [AppSideColumn] and the tablet context pane's
/// footer: one outlined surface with a row per link (48 dp each).
class AppSideLinks extends StatelessWidget {
  const AppSideLinks({super.key, required this.links});

  final List<AppSideLink> links;

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [for (final link in links) _LinkRow(link: link)],
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.link});

  final AppSideLink link;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      minTileHeight: AppSpacing.minTapTarget,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      leading: Icon(link.icon, color: colors.onSurfaceVariant),
      title: Text(link.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: link.onTap,
    );
  }
}
