import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/post/card/post_card.dart'
    show PostLinkPreview;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/display/pin_to_home.dart';
import '../../../../shared/widgets/user/user_facepile.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../posts/domain/post_text_parser.dart';
import '../../domain/list_look.dart';
import '../bloc/list_detail_state.dart';
import 'list_follow_button.dart';

/// The top of a List's page: its drawing with Back, Share and the menu on it,
/// then what it is about, who made it, who is on it and what to do with it.
class ListDetailHeader extends StatelessWidget {
  const ListDetailHeader({
    super.key,
    required this.listId,
    required this.state,
    required this.isOwner,
    required this.topInset,
    required this.onBack,
    required this.onShare,
    required this.onMembers,
    required this.onOwner,
    required this.onTogglePin,
    required this.onEdit,
    required this.onRetry,
    required this.onToggleFollow,
    this.menu,
    this.showFollows = false,
    this.canFollow = false,
  });

  final String listId;
  final ListDetailState state;
  final bool isOwner;

  /// The status bar's height: the drawing runs behind it.
  final double topInset;
  final VoidCallback onBack;

  /// Called with the button's own context (the menu opens from it).
  final ValueChanged<BuildContext> onShare;
  final VoidCallback onMembers;
  final VoidCallback onOwner;
  final VoidCallback onTogglePin;
  final VoidCallback onEdit;
  final VoidCallback onRetry;
  final VoidCallback onToggleFollow;
  final Widget? menu;

  /// The `list_follows` flag is on: show the follower count.
  final bool showFollows;

  /// Offer Follow / Following (a public List of someone else).
  final bool canFollow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final phone = constraints.maxWidth < AppBreakpoints.mobile;
      final list = state.header;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height:
                topInset +
                (phone ? AppListsLayout.coverPhone : AppListsLayout.coverWide),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppScene(list == null ? sceneOf(listId) : listScene(list)),
                Positioned(
                  top: topInset + AppProfileLayout.buttonInset,
                  left: AppProfileLayout.buttonInset,
                  right: AppProfileLayout.buttonInset,
                  child: Row(
                    spacing: AppSpacing.sm,
                    children: [
                      AppRoundAction.material(
                        icon: Icons.arrow_back,
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        onPressed: onBack,
                      ),
                      const Spacer(),
                      if (list != null &&
                          !list.isPrivate &&
                          ShareLinksScope.maybeOf(context) != null)
                        Builder(
                          builder: (context) => AppRoundAction(
                            icon: DzIcons.share,
                            tooltip: 'Share List',
                            onPressed: () => onShare(context),
                          ),
                        ),
                      ?menu,
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: phone ? AppSpacing.md : AppProfileLayout.gutterWide,
              vertical: AppSpacing.smd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _text(context, list),
            ),
          ),
          const Divider(height: 1),
        ],
      );
    },
  );

  List<Widget> _text(BuildContext context, pb.ListInfo? list) {
    final theme = Theme.of(context);
    final title = Semantics(
      header: true,
      child: Text(
        list?.name ?? 'List',
        style: theme.textTheme.titleLarge?.copyWith(
          fontSize: AppProfileLayout.namePhone,
          height: AppTypeTokens.displayLineHeight,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (list == null) {
      return [
        title,
        if (state.headerFailed)
          AppPillButton(
            label: "Couldn't load List details. Retry",
            variant: AppButtonVariant.text,
            onPressed: onRetry,
          ),
      ];
    }
    final about = list.description.trim();
    final hint = pinToHomeHint(
      pinned: state.pinned,
      full: state.pinFull,
      writeUnavailable: state.pinWriteUnavailable,
    );
    return [
      title,
      if (about.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xs),
        Text(about, style: theme.textTheme.bodyLarge),
        for (final uri in postLinks(about))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: PostLinkPreview(key: ValueKey(uri), uri: uri, compact: true),
          ),
      ],
      if (!isOwner && list.owner.handle.isNotEmpty)
        _Owner(list: list, onTap: onOwner),
      _People(
        list: list,
        faces: state.recentMembers,
        followers: showFollows,
        onTap: onMembers,
      ),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          if (canFollow)
            ListFollowButton(
              listName: list.name,
              following: list.followedByViewer,
              busy: state.followBusy,
              onToggle: onToggleFollow,
            ),
          PinToHomeButton(
            pinned: state.pinned,
            full: state.pinFull,
            writeUnavailable: state.pinWriteUnavailable,
            busy: state.pinBusy,
            onToggle: onTogglePin,
          ),
          if (isOwner)
            AppPillButton(
              label: 'Edit List',
              variant: AppButtonVariant.outline,
              compact: true,
              onPressed: onEdit,
            ),
        ],
      ),
      if (hint != null) Text(hint, style: theme.textTheme.bodySmall),
    ];
  }
}

/// "By Olivia Owner" with the tick: opens their profile.
class _Owner extends StatelessWidget {
  const _Owner({required this.list, required this.onTap});

  final pb.ListInfo list;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final owner = list.owner;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: context.appColors.accentText,
      fontWeight: FontWeight.w600,
    );
    final name = owner.displayName.isEmpty
        ? '@${owner.handle}'
        : owner.displayName;
    final tick = verifiedKindOf(
      brand: owner.verified,
      subscriber: owner.subscriptionVerified,
    );
    return Semantics(
      button: true,
      // The tick's own node is excluded with the rest: it is said here.
      label: ['List by $name', ?tick?.label, '@${owner.handle}'].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: Text.rich(
              TextSpan(
                text: 'By $name',
                children: [
                  if (tick != null) ...[
                    const TextSpan(text: ' '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: VerifiedBadge(
                        kind: tick,
                        nameStyle: style,
                        inTextSpan: true,
                      ),
                    ),
                  ],
                ],
              ),
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}

/// The newest faces and "18 people, 240 followers, public": opens the people.
class _People extends StatelessWidget {
  const _People({
    required this.list,
    required this.faces,
    required this.followers,
    required this.onTap,
  });

  final pb.ListInfo list;
  final List<graph.UserListItem> faces;
  final bool followers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strong = TextStyle(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w700,
    );
    final facts = [
      (
        formatCompactCount(list.memberCount),
        list.memberCount == 1 ? ' person' : ' people',
      ),
      if (followers)
        (
          formatCompactCount(list.followerCount),
          list.followerCount == 1 ? ' follower' : ' followers',
        ),
    ];
    final audience = list.isPrivate ? 'private' : 'public';
    return Semantics(
      button: true,
      label: [for (final (n, noun) in facts) '$n$noun', audience].join(', '),
      hint: 'Shows the people on this List',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            children: [
              if (faces.isNotEmpty) ...[
                UserFacepile(people: faces),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (final (n, noun) in facts) ...[
                        TextSpan(text: n, style: strong),
                        TextSpan(text: '$noun, '),
                      ],
                      TextSpan(text: audience),
                    ],
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
