import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/widgets/post/post_card.dart' show PostLinkPreview;
import '../../../../shared/widgets/primitives/app_avatar.dart';
import '../../../../shared/widgets/primitives/app_rings.dart';
import '../../../../shared/widgets/primitives/pin_to_home.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../domain/lists_feature_flag.dart';
import '../../../posts/domain/post_text_parser.dart';
import 'list_follow_button.dart';
import '../bloc/list_detail_state.dart';
import 'list_row.dart';
import 'list_unavailable_view.dart';
import 'lists_page_chrome.dart';

/// The phone hero uses 44 dp controls from the List detail design.
final ButtonStyle kListHeroIconStyle = IconButton.styleFrom(
  minimumSize: const Size.square(44),
  maximumSize: const Size.square(44),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  foregroundColor: AppPalette.white,
  visualDensity: VisualDensity.standard,
);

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
      : DecoratedBox(
          key: const ValueKey('list-hero'),
          decoration: const BoxDecoration(
            gradient: AppGradients.hero,
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(AppListsLayout.heroWideRadius),
            ),
          ),
          child: ClipRect(
            child: Stack(
              children: [
                Positioned.fill(
                  child: AppRings(
                    rings: const [
                      (
                        AppListsLayout.heroRingSize,
                        AppListsLayout.heroRingAlpha,
                      ),
                    ],
                    color: AppPalette.tealElectric,
                    centre: (size) => Offset(
                      size.width + AppListsLayout.heroRingOffsetX,
                      AppListsLayout.heroRingOffsetY,
                    ),
                  ),
                ),
                DefaultTextStyle.merge(
                  style: const TextStyle(color: AppPalette.pearl),
                  child: IconTheme(
                    data: const IconThemeData(color: AppPalette.pearl),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppListsLayout.heroGutter,
                        AppListsLayout.heroWideTop,
                        AppListsLayout.heroGutter,
                        AppListsLayout.heroWideBottom,
                      ),
                      child: _wideBody(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
            child: Text('List', style: _titleStyle(theme)),
          ),
          if (state.headerFailed)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppPalette.pearl),
              onPressed: onRetry,
              child: const Text("Couldn't load List details. Retry"),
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
        Semantics(header: true, child: _Title(name: header.name)),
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
                    AppAvatar(url: owner.avatarUrl, radius: 12),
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
                      VerifiedBadge(kind: ownerTick, onDark: true),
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
            _Stat(
              count: header.memberCount,
              noun: header.memberCount == 1 ? 'Member' : 'Members',
              spoken: listMemberCountLabel(header.memberCount),
              onTap: onMembers,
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
              OutlinedButton(
                style: kListOnDarkOutlinedButtonStyle,
                onPressed: onEdit,
                child: const Text('Edit List'),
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

  static TextStyle? _titleStyle(ThemeData theme) {
    const size = AppListsLayout.heroWideTitle;
    return theme.textTheme.displaySmall?.copyWith(
      fontSize: size,
      fontWeight: AppTypeTokens.weightDisplay,
      height: AppTypeTokens.displayLineHeight,
      letterSpacing: size * AppTypeTokens.displayTracking,
      color: AppPalette.pearl,
    );
  }
}

/// The name as the mocks' display title, its last word in electric teal
/// ("Coffee club" with "club" teal). No full stop is added: the name is
/// the owner's text, as on the plan hero.
class _Title extends StatelessWidget {
  const _Title({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final style = ListDetailHeader._titleStyle(Theme.of(context));
    final trimmed = name.trim();
    final cut = trimmed.lastIndexOf(' ') + 1;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: trimmed.substring(0, cut)),
          TextSpan(
            text: trimmed.substring(cut),
            style: const TextStyle(color: AppPalette.tealElectric),
          ),
        ],
      ),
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

  static const _title = TextStyle(
    fontFamily: AppFonts.body,
    color: AppPalette.white,
    fontSize: 26,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 31 / 26,
  );

  static const _metadata = TextStyle(
    fontFamily: AppFonts.body,
    color: AppPalette.mutedOnDark,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 17 / 14,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) {
    final state = header.state;
    final list = state.header;
    return Material(
      key: const ValueKey('list-hero'),
      color: AppPalette.navy,
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: AppRings(
              rings: const [(100, 0.3), (190, 0.15)],
              color: AppPalette.tealElectric,
              centre: (size) => Offset(size.width - 50, 40),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (header.onBack != null)
                  Row(
                    children: [
                      IconButton(
                        style: kListHeroIconStyle,
                        tooltip: 'Back',
                        icon: const DzIcon(
                          DzIcons.back,
                          size: 22,
                          color: AppPalette.white,
                        ),
                        onPressed: header.onBack,
                      ),
                      const Spacer(),
                      ?header.menu,
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(list?.name.trim() ?? 'List', style: _title),
                      ),
                      if (list == null && state.headerFailed)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: AppPalette.white,
                          ),
                          onPressed: header.onRetry,
                          child: const Text(
                            "Couldn't load List details. Retry",
                          ),
                        ),
                      if (list != null) ..._details(list),
                    ],
                  ),
                ),
              ],
            ),
          ),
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
                    child: VerifiedBadge(kind: ownerTick, onDark: true),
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
              child: _stat(list.memberCount, 'Member'),
            ),
          ),
          if (header.showFollows) _stat(list.followerCount, 'Follower'),
        ],
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              hint: state.pinned ? 'Unpin from Home' : null,
              child: OutlinedButton(
                style: _actionStyle(selected: state.pinned),
                onPressed: canPin ? header.onTogglePin : null,
                child: Text(state.pinned ? 'Pinned to Home' : 'Pin to Home'),
              ),
            ),
          ),
          if (header.isOwner || header.canFollow) ...[
            const SizedBox(width: 10),
            Expanded(
              child: header.isOwner
                  ? OutlinedButton(
                      style: _actionStyle(),
                      onPressed: header.onEdit,
                      child: const Text('Edit List'),
                    )
                  : ListFollowButton(
                      listName: list.name,
                      following: list.followedByViewer,
                      busy: state.followBusy,
                      onDark: true,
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

  static Widget _stat(int count, String noun) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 14),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$count',
            style: const TextStyle(
              color: AppPalette.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: ' $noun${count == 1 ? '' : 's'}'),
        ],
      ),
      style: _metadata,
    ),
  );

  static ButtonStyle _actionStyle({bool selected = false}) =>
      OutlinedButton.styleFrom(
        foregroundColor: selected ? AppPalette.navy : AppPalette.white,
        backgroundColor: selected
            ? AppPalette.tealElectric
            : Colors.transparent,
        disabledForegroundColor: selected
            ? AppPalette.navy
            : AppPalette.mutedOnDark,
        disabledBackgroundColor: selected ? AppPalette.tealElectric : null,
        side: BorderSide(
          color: selected ? AppPalette.tealElectric : AppPalette.white40,
          width: 1,
        ),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        shape: const StadiumBorder(),
        textStyle: _metadata.copyWith(fontWeight: FontWeight.w700),
      );
}
