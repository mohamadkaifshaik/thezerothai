import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/post/post_card.dart' show PostLinkPreview;
import '../../../../shared/widgets/primitives/app_avatar.dart';
import '../../../../shared/widgets/primitives/app_rings.dart';
import '../../../../shared/widgets/primitives/pin_to_home.dart';
import '../../domain/lists_feature_flag.dart';
import '../../../posts/domain/post_text_parser.dart';
import 'list_follow_button.dart';
import '../bloc/list_detail_state.dart';
import 'list_row.dart';
import 'list_unavailable_view.dart';
import 'lists_page_chrome.dart';

/// The phone hero's controls retain a 48 dp target.
final ButtonStyle kListHeroIconStyle = IconButton.styleFrom(
  minimumSize: const Size.square(AppSpacing.minTapTarget),
  foregroundColor: AppPalette.pearl,
);

/// The top of `/lists/:id` (the mocks' navy hero): the "List · Public" kicker,
/// the name as a display title with its last word in electric teal, the
/// description, the owner row, "N Members" and the Pin / Unpin and Edit List
/// buttons. Presentation only; the screen wires the callbacks.
///
/// - On a phone the hero also holds Back and the overflow menu ([onBack],
///   [menu]); the wide layouts put them in a top bar above it.
/// - Edit List is for the [isOwner] only; Pin / Unpin is for everyone who can
///   see the List. At [kMaxPinnedHomeTabs] pinned, Pin is disabled and a hint
///   says why. The buttons wrap, so they fit at 360 dp and text scale 2.0.
/// - Without a header (offline cold start) a plain "List" title shows, with
///   Retry when the one `GetList` fell through.
/// - With [showFollows] (the `list_follows` flag) the "N Followers" stat sits
///   beside "N Members" (the owner sees it too) and, when [canFollow] (a public
///   List that is not the viewer's), a Follow / Following button joins Pin.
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
  Widget build(BuildContext context) {
    final phone = isListsPhone(context);
    return DecoratedBox(
      key: const ValueKey('list-hero'),
      decoration: BoxDecoration(
        color: phone ? AppPalette.navy : null,
        gradient: phone ? null : AppGradients.hero,
        borderRadius: phone
            ? null
            : const BorderRadius.vertical(
                bottom: Radius.circular(AppListsLayout.heroWideRadius),
              ),
      ),
      child: ClipRect(
        child: Stack(
          children: [
            if (phone)
              Positioned.fill(
                child: AppRings(
                  rings: const [(100, 0.3), (190, 0.15)],
                  color: AppPalette.tealElectric,
                  centre: (size) => Offset(size.width - 50, 40),
                ),
              )
            else
              Positioned.fill(
                child: AppRings(
                  rings: const [
                    (AppListsLayout.heroRingSize, AppListsLayout.heroRingAlpha),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (phone && onBack != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                        child: Row(
                          children: [
                            IconButton(
                              style: kListHeroIconStyle,
                              tooltip: 'Back',
                              icon: const Icon(Icons.chevron_left, size: 22),
                              onPressed: onBack,
                            ),
                            const Spacer(),
                            ?menu,
                          ],
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        phone ? 16 : AppListsLayout.heroGutter,
                        phone ? 4 : AppListsLayout.heroWideTop,
                        phone ? 16 : AppListsLayout.heroGutter,
                        phone
                            ? AppListsLayout.heroPhoneBottom
                            : AppListsLayout.heroWideBottom,
                      ),
                      child: _body(context, phone),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, bool phone) {
    final theme = Theme.of(context);
    final header = state.header;
    if (header == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('List', style: _titleStyle(theme, phone)),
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
    final bodySize = phone
        ? AppListsLayout.heroPhoneBody
        : AppListsLayout.heroWideBody;
    final owner = header.owner;
    final ownerName = owner.displayName.isEmpty
        ? '@${owner.handle}'
        : owner.displayName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'List · ${header.isPrivate ? 'Private' : 'Public'}'.toUpperCase(),
          style: AppTextStyles.eyebrow(theme)
              .copyWith(color: AppPalette.tealElectric),
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          header: true,
          child: _Title(name: header.name, phone: phone),
        ),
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
            label: 'List by $ownerName, @${owner.handle}',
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
              phone: phone,
              onTap: onMembers,
            ),
            if (showFollows)
              _Stat(
                count: header.followerCount,
                noun: header.followerCount == 1 ? 'Follower' : 'Followers',
                spoken: listFollowerCountLabel(header.followerCount),
                phone: phone,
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

  static TextStyle? _titleStyle(ThemeData theme, bool phone) {
    if (phone) {
      return const TextStyle(
        fontFamily: AppFonts.body,
        color: AppPalette.pearl,
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      );
    }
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
  const _Title({required this.name, required this.phone});

  final String name;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final style = ListDetailHeader._titleStyle(Theme.of(context), phone);
    final trimmed = name.trim();
    if (phone) return Text(trimmed, style: style);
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
    required this.phone,
    this.onTap,
  });

  final int count;
  final String noun;
  final String spoken;
  final bool phone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bodySize = phone
        ? AppListsLayout.heroPhoneBody
        : AppListsLayout.heroWideBody;
    final text = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$count',
            style: TextStyle(
              fontSize: phone
                  ? AppListsLayout.heroPhoneStat
                  : AppListsLayout.heroWideStat,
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
