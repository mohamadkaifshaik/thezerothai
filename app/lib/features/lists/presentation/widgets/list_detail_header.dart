import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/widgets/post/card/post_card.dart'
    show PostLinkPreview;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_navy_hero.dart';
import '../../../../shared/widgets/primitives/display/pin_to_home.dart';
import '../../../../shared/widgets/user/user_facepile.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../domain/lists_feature_flag.dart';
import '../../../posts/domain/post_text_parser.dart';
import 'list_follow_button.dart';
import '../bloc/list_detail_state.dart';
import 'list_row.dart';
import 'lists_page_chrome.dart';

/// The phone hero uses 44 dp controls from the List detail design.
final ButtonStyle kListHeroIconStyle = kNavyHeroIconStyle;

/// Shows the list's metadata and actions in the phone or wide layout.
class ListDetailHeader extends StatelessWidget {
  const ListDetailHeader({
    super.key,
    required this.state,
    required this.isOwner,
    required this.onMembers,
    required this.onOwner,
    required this.onTogglePin,
    required this.onEdit,
    required this.onRetry,
    this.onBack,
    this.menu,
    this.showFollows = false,
    this.canFollow = false,
    this.onToggleFollow,
  });

  final ListDetailState state;
  final bool isOwner;
  final VoidCallback onMembers;
  final VoidCallback onOwner;
  final VoidCallback onTogglePin;
  final VoidCallback onEdit;
  final VoidCallback onRetry;

  /// The phone's Back, inside the hero.
  final VoidCallback? onBack;

  /// The phone's overflow menu (Report), inside the hero.
  final Widget? menu;

  /// The `list_follows` flag is on: show the follower count.
  final bool showFollows;

  /// Offer Follow / Following (a public List of someone else).
  final bool canFollow;
  final VoidCallback? onToggleFollow;

  @override
  Widget build(BuildContext context) => isListsPhone(context)
      ? _PhoneListHero(header: this)
      : AppNavyHeroCard(
          key: const ValueKey('list-hero'),
          child: _wideBody(context),
        );

  Widget _wideBody(BuildContext context) {
    final theme = Theme.of(context);
    final header = state.header;
    if (header == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('List', style: NavyHeroDisplayTitle.styleOf(theme)),
          ),
          if (state.headerFailed)
            AppPillButton(
              label: "Couldn't load List details. Retry",
              variant: AppButtonVariant.text,
              onDark: true,
              onPressed: onRetry,
            ),
        ],
      );
    }
    final hint = pinToHomeHint(
      pinned: state.pinned,
      full: state.pinFull,
      writeUnavailable: state.pinWriteUnavailable,
    );
    const muted = AppPalette.mutedOnDark;
    const bodySize = AppListsLayout.heroWideBody;
    final owner = header.owner;
    final ownerName = owner.displayName.isEmpty
        ? '@${owner.handle}'
        : owner.displayName;
    final ownerTick = verifiedKindOf(
      brand: owner.verified,
      subscriber: owner.subscriptionVerified,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'List · ${header.isPrivate ? 'Private' : 'Public'}'.toUpperCase(),
          style: AppTextStyles.eyebrow(theme)
              .copyWith(color: AppPalette.tealElectric),
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(header: true, child: NavyHeroDisplayTitle(name: header.name)),
        if (header.description.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            header.description,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontSize: bodySize,
              color: muted,
            ),
          ),
          for (final uri in postLinks(header.description))
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: PostLinkPreview(
                key: ValueKey(uri),
                uri: uri,
                compact: true,
              ),
            ),
        ],
        if (owner.userId.isNotEmpty)
          Semantics(
            button: true,
            // The tick's own node is excluded with the rest: it is said here.
            label: [
              'List by $ownerName',
              ?ownerTick?.label,
              '@${owner.handle}',
            ].join(', '),
            excludeSemantics: true,
            onTap: onOwner,
            child: InkWell(
              onTap: onOwner,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTapTarget,
                ),
                child: Row(
                  children: [
                    AppAvatar(
                      url: owner.avatarUrl,
                      radius: 12,
                      name: owner.displayName.isEmpty
                          ? owner.handle
                          : owner.displayName,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        ownerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppPalette.pearl,
                        ),
                      ),
                    ),
                    if (ownerTick != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      // The hero is dark in every theme.
                      VerifiedBadge(
                        kind: ownerTick,
                        onDark: true,
                        nameStyle: theme.textTheme.titleSmall?.copyWith(
                          color: AppPalette.pearl,
                        ),
                      ),
                    ],
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        '@${owner.handle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Wrap(
          spacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.recentMembers.isNotEmpty) ...[
                  UserFacepile(
                    people: state.recentMembers,
                    size: 32,
                    ringColor: AppPalette.navy,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(
                  child: _Stat(
                    count: header.memberCount,
                    noun: header.memberCount == 1 ? 'Member' : 'Members',
                    spoken: listMemberCountLabel(header.memberCount),
                    onTap: onMembers,
                  ),
                ),
              ],
            ),
            if (showFollows)
              _Stat(
                count: header.followerCount,
                noun: header.followerCount == 1 ? 'Follower' : 'Followers',
                spoken: listFollowerCountLabel(header.followerCount),
              ),
          ],
        ),
        Wrap(
          spacing: AppListsLayout.heroButtonGap,
          runSpacing: AppListsLayout.heroButtonGap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PinToHomeButton(
              onDark: true,
              pinned: state.pinned,
              full: state.pinFull,
              writeUnavailable: state.pinWriteUnavailable,
              busy: state.pinBusy,
              onToggle: onTogglePin,
            ),
            if (showFollows && canFollow)
              ListFollowButton(
                listName: header.name,
                following: header.followedByViewer,
                busy: state.followBusy,
                onDark: true,
                onToggle: onToggleFollow ?? () {},
              ),
            if (isOwner)
              AppPillButton(
                label: 'Edit List',
                variant: AppButtonVariant.outline,
                onDark: true,
                onPressed: onEdit,
              ),
          ],
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              hint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
      ],
    );
  }
}

/// "N Members" / "N Followers": a bold count and a muted noun. With [onTap]
/// it is a 48 dp button (Members opens the members page); without, plain text.
class _Stat extends StatelessWidget {
  const _Stat({
    required this.count,
    required this.noun,
    required this.spoken,
    this.onTap,
  });

  final int count;
  final String noun;
  final String spoken;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const bodySize = AppListsLayout.heroWideBody;
    final text = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$count',
            style: TextStyle(
              fontSize: AppListsLayout.heroWideStat,
              fontWeight: FontWeight.w800,
              color: AppPalette.pearl,
            ),
          ),
          TextSpan(
            text: ' $noun',
            style: TextStyle(fontSize: bodySize, color: AppPalette.mutedOnDark),
          ),
        ],
      ),
    );
    return Semantics(
      button: onTap != null,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Align(widthFactor: 1, child: text),
        ),
      ),
    );
  }
}

class _PhoneListHero extends StatelessWidget {
  const _PhoneListHero({required this.header});

  final ListDetailHeader header;

  static const _title = kNavyHeroTitleStyle;
  static const _metadata = kNavyHeroMetadataStyle;

  @override
  Widget build(BuildContext context) {
    final state = header.state;
    final list = state.header;
    return AppNavyHero(
      key: const ValueKey('list-hero'),
      onBack: header.onBack,
      menu: header.menu,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(list?.name.trim() ?? 'List', style: _title),
          ),
          if (list == null && state.headerFailed)
            AppPillButton(
              label: "Couldn't load List details. Retry",
              variant: AppButtonVariant.text,
              onDark: true,
              onPressed: header.onRetry,
            ),
          if (list != null) ..._details(list),
        ],
      ),
    );
  }

  List<Widget> _details(pb.ListInfo list) {
    final state = header.state;
    final owner = list.owner;
    final hasOwner = owner.userId.isNotEmpty && owner.handle.isNotEmpty;
    final visibility = list.isPrivate ? 'Private' : 'Public';
    final description = list.description.trim();
    final ownerTick = hasOwner
        ? verifiedKindOf(
            brand: owner.verified,
            subscriber: owner.subscriptionVerified,
          )
        : null;
    final lead = [
      if (description.isNotEmpty) description,
      if (hasOwner) 'By @${owner.handle}',
    ].join(' ');
    final tail = hasOwner
        ? ' · $visibility'
        : lead.isEmpty
        ? visibility
        : ' $visibility';
    // The tick follows @handle. Its own node is excluded with the rest of
    // the owner link: the link's label says it, once, after the handle.
    final metadata = ownerTick == null
        ? '$lead$tail'
        : '$lead, ${ownerTick.label}$tail';
    final text = ownerTick == null
        ? Text(metadata, style: _metadata)
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(text: lead),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.xs,
                    ),
                    // The hero is navy in every theme.
                    child: VerifiedBadge(
                      kind: ownerTick,
                      onDark: true,
                      nameStyle: _metadata,
                      inTextSpan: true,
                    ),
                  ),
                ),
                TextSpan(text: tail),
              ],
            ),
            style: _metadata,
          );
    final canPin =
        !state.pinBusy &&
        (state.pinned || (!state.pinFull && !state.pinWriteUnavailable));
    final hint = pinToHomeHint(
      pinned: state.pinned,
      full: state.pinFull,
      writeUnavailable: state.pinWriteUnavailable,
    );
    return [
      const SizedBox(height: 4),
      if (hasOwner)
        Semantics(
          button: true,
          label: metadata,
          excludeSemantics: true,
          onTap: header.onOwner,
          child: InkWell(onTap: header.onOwner, child: text),
        )
      else
        text,
      for (final uri in postLinks(description))
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: PostLinkPreview(key: ValueKey(uri), uri: uri, compact: true),
        ),
      Wrap(
        spacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            button: true,
            label: listMemberCountLabel(list.memberCount),
            excludeSemantics: true,
            onTap: header.onMembers,
            child: InkWell(
              onTap: header.onMembers,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.recentMembers.isNotEmpty) ...[
                      UserFacepile(
                        people: state.recentMembers,
                        size: 26,
                        ringColor: AppPalette.navy,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    NavyHeroStat(count: list.memberCount, noun: 'Member'),
                  ],
                ),
              ),
            ),
          ),
          if (header.showFollows)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 14),
              child: NavyHeroStat(count: list.followerCount, noun: 'Follower'),
            ),
        ],
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              hint: state.pinned ? 'Unpin from Home' : null,
              child: AppPillButton(
                label: state.pinned ? 'Pinned to Home' : 'Pin to Home',
                variant: state.pinned
                    ? AppButtonVariant.primary
                    : AppButtonVariant.outline,
                compact: true,
                onDark: true,
                stretch: true,
                onPressed: canPin ? header.onTogglePin : null,
              ),
            ),
          ),
          if (header.isOwner || header.canFollow) ...[
            const SizedBox(width: 10),
            Expanded(
              child: header.isOwner
                  ? AppPillButton(
                      label: 'Edit List',
                      variant: AppButtonVariant.outline,
                      compact: true,
                      onDark: true,
                      stretch: true,
                      onPressed: header.onEdit,
                    )
                  : ListFollowButton(
                      listName: list.name,
                      following: list.followedByViewer,
                      busy: state.followBusy,
                      onDark: true,
                      height: 44,
                      expanded: true,
                      onToggle: header.onToggleFollow ?? () {},
                    ),
            ),
          ],
        ],
      ),
      if (hint != null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(hint, style: _metadata),
        ),
    ];
  }
}
