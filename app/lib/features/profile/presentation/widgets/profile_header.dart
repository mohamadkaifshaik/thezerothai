import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/telemetry/analytics_event.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart'
    show ReportTargetType;
import '../../../../shared/format/profile_website.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/post/card/post_trust_widgets.dart'
    show ReplyLimitsNotice;
import '../../../../shared/widgets/post/link_preview/open_link.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../../shared/widgets/user/follow_button.dart';
import '../../../../shared/widgets/user/protected_badge.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../graph/domain/common_ground_line.dart';
import '../../../graph/domain/graph_list_extra.dart';
import '../../../graph/presentation/bloc/relationship_cubit.dart';
import '../../../graph/presentation/bloc/relationship_state.dart';
import '../../../graph/presentation/graph_error_messages.dart';
import '../../../lists/data/lists_repository.dart';
import '../../../lists/presentation/widgets/add_to_lists_sheet.dart';
import '../../../moderation/presentation/report_sheet.dart';
import '../../../posts/domain/post_text_parser.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_more_button.dart';
import 'block_confirmation_dialog.dart';
import 'profile_social_links_row.dart';

part 'profile_counts.dart';
part 'profile_header_menu.dart';
part 'profile_metadata.dart';

/// The profile header, the same at every size: a drawing that belongs to the
/// account with Back, Share and Settings or the menu on it, the photo over its
/// lower edge with the actions beside it, then the name, `@handle`, bio, meta
/// row and one row of counts.
///
/// On another's profile, with the graph flag on, the actions are Message and a
/// [FollowButton], and the menu holds Mute, Block, Lists and Report. The tabs
/// and what they show belong to the profile screen.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.profile,
    required this.isOwnProfile,
    required this.graphEnabled,
    this.relationship,
    this.onRelationshipChanged,
    this.onEditProfile,
    this.reportsEnabled = false,
    this.nameKey,
    this.followedBy = false,
    this.plansHosted,
    this.onPlansHosted,
    this.onReposts,
    this.commonGround,
    this.onOpenWebsite,
    this.onMessage,
    this.listsEnabled = false,
    this.interactive = true,
    this.avatarBytes,
    this.topInset = 0,
    this.onBack,
  });

  /// The drawing starts at the top of the screen, behind the app bar: the
  /// status-bar inset it draws under.
  final double topInset;

  /// Back, on the drawing (a pushed profile). Null: none.
  final VoidCallback? onBack;
  final identity.Profile profile;
  final bool isOwnProfile;

  /// False draws the header inert, for a preview ("How others see you" on
  /// Edit profile): the counts and the website look the same but are not
  /// links, so nothing in it can be tapped or activated.
  final bool interactive;

  /// An unsaved photo (Edit profile's on-device preview), drawn over the
  /// saved one. Null draws the saved image.
  final Uint8List? avatarBytes;

  /// Adds "Add or remove from Lists" and "View Lists" to the overflow menu of
  /// another user's profile. Only given when `lists` is on.
  final bool listsEnabled;

  /// Shows the round "Message" (envelope) button left of Follow on another
  /// user's profile and calls this when it is tapped. Only given when
  /// `messaging` is on for the caller. The button is still left out while the
  /// viewer blocks the profile (a profile that blocks the viewer is never
  /// loaded: the server answers NOT_FOUND). Null hides it.
  final VoidCallback? onMessage;

  /// The profile follows the viewer
  /// (`GetProfileRelationship.followed_by`): shows the "Follows you" chip next
  /// to the handle and turns Follow into "Follow back". Only read with the
  /// graph flag on, on another user's profile, and not while the viewer
  /// blocks them.
  final bool followedBy;

  /// How many public plans they have hosted to the end. Null (not known) and
  /// 0 are left out.
  final int? plansHosted;

  /// Opens those plans, from their count.
  final VoidCallback? onPlansHosted;

  /// Shows their reposts (a row of someone else's menu); null for no row.
  final VoidCallback? onReposts;

  /// What the viewer shares with them; the people it names stand under the
  /// counts.
  final graph.CommonGround? commonGround;

  /// Opens the profile's website. Defaults to [openExternalLink] (external
  /// browser, a new tab on web) plus a "Couldn't open link." snackbar.
  final void Function(Uri uri)? onOpenWebsite;

  /// Put on the display name so the profile screen can tell when it scrolls
  /// under the app bar (the app-bar name fades in then).
  final Key? nameKey;

  /// Offers "Report @handle" on other people's profiles (the `reports` flag).
  /// Works with or without the graph menu.
  final bool reportsEnabled;

  /// Shows an "Edit profile" button on the viewer's own profile (only
  /// given when the `profile_snapshot` flag is on). Null hides it.
  final VoidCallback? onEditProfile;
  final bool graphEnabled;

  /// The viewer's relationship to [profile], if known. Null for the
  /// viewer's own profile, when the graph flag is off, or if the fetch
  /// failed — in every case, no follow/block/mute affordance is shown.
  final graph.Relationship? relationship;
  final ValueChanged<graph.Relationship>? onRelationshipChanged;

  @override
  Widget build(BuildContext context) {
    final relationship = this.relationship;
    if (isOwnProfile || !graphEnabled || relationship == null) {
      return _ProfileHeaderBody(header: this, showActions: false);
    }
    return BlocProvider(
      create: (context) => RelationshipCubit(
        graphRepository: context.read<GraphRepository>(),
        userId: profile.userId,
        initial: relationship,
        targetIsPrivate: profile.isPrivate,
      ),
      child: BlocListener<RelationshipCubit, RelationshipState>(
        listener: (context, state) {
          onRelationshipChanged?.call(state.relationship);
          final error = state.error;
          if (error != null) {
            showAppSnack(context, relationshipErrorMessage(error));
          }
        },
        child: _ProfileHeaderBody(header: this, showActions: true),
      ),
    );
  }
}

class _ProfileHeaderBody extends StatelessWidget {
  const _ProfileHeaderBody({required this.header, required this.showActions});

  final ProfileHeader header;

  /// Follow, Mute and Block (a [RelationshipCubit] is above).
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final blocking =
        showActions &&
        context.select((RelationshipCubit c) => c.state.relationship.blocking);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Its own width, for the preview in a dialog. A page between two
        // column lines is 2 dp narrower than the column.
        final phone = constraints.maxWidth < AppSize.contentMax - 2;
        final gutter = phone ? AppSpacing.md : AppProfileLayout.gutterWide;
        final photo = phone
            ? AppProfileLayout.avatarPhone
            : AppProfileLayout.avatarWide;
        final cover =
            header.topInset +
            (phone ? AppProfileLayout.coverPhone : AppProfileLayout.coverWide);
        // How far the photo hangs below the drawing.
        final below =
            photo -
            (phone ? AppProfileLayout.overPhone : AppProfileLayout.overWide);
        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: cover,
                  child: AppScene(sceneOf(header.profile.userId)),
                ),
                // At least as tall as the photo's lower part; it grows with
                // the actions, whose labels wrap at a large text size, so
                // they never cover the name.
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: below + 10),
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start:
                          gutter +
                          photo +
                          AppProfileLayout.ring +
                          AppSpacing.sm,
                      // The pill's foot stands with the photo's.
                      top:
                          below -
                          (AppSpacing.minTapTarget + AppSize.pillCompact) / 2,
                      end: gutter,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: Semantics(
                        container: true,
                        explicitChildNodes: true,
                        sortKey: const OrdinalSortKey(2),
                        child: _actions(context, blocking: blocking),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  container: true,
                  explicitChildNodes: true,
                  sortKey: const OrdinalSortKey(1),
                  child: AppTapAreaHost(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 14),
                      child: _identity(
                        context,
                        phone: phone,
                        blocking: blocking,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            PositionedDirectional(
              start: gutter - AppProfileLayout.ring,
              top: cover + below - photo - AppProfileLayout.ring,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).scaffoldBackgroundColor,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppProfileLayout.ring),
                  child: AppAvatar(
                    url: header.profile.avatarUrl,
                    radius: photo / 2,
                    bytes: header.avatarBytes,
                    name: header.profile.displayName,
                  ),
                ),
              ),
            ),
            Positioned(
              top: header.topInset + AppProfileLayout.buttonInset,
              left: AppProfileLayout.buttonInset,
              right: AppProfileLayout.buttonInset,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                sortKey: const OrdinalSortKey(0),
                child: _buttons(context),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Back, Share and Settings (the own profile) or the menu, on the drawing.
  Widget _buttons(BuildContext context) {
    final profile = header.profile;
    final interactive = header.interactive;
    final reports = header.reportsEnabled && !header.isOwnProfile;
    final lists = header.listsEnabled && !header.isOwnProfile;
    return Row(
      spacing: AppSpacing.sm,
      children: [
        if (header.onBack case final back?)
          AppIconButton(
            onCover: true,
            icon: DzIcons.back,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: back,
          ),
        const Spacer(),
        if (interactive && ShareLinksScope.maybeOf(context) != null)
          Builder(
            builder: (context) => AppIconButton(
              onCover: true,
              icon: DzIcons.share,
              tooltip: 'Share profile',
              onPressed: () => _shareProfile(context, profile.handle),
            ),
          ),
        if (interactive && header.isOwnProfile)
          AppIconButton(
            onCover: true,
            icon: DzIcons.gear,
            tooltip: 'Settings',
            onPressed: () => context.go(AppRouter.settingsPath),
          ),
        if (interactive && showActions)
          _OverflowMenu(
            profile: profile,
            canReport: reports,
            listsEnabled: lists,
            onReposts: header.onReposts,
          )
        else if (interactive &&
            !header.isOwnProfile &&
            (reports || lists || header.onReposts != null))
          _ReportOnlyMenu(
            profile: profile,
            canReport: reports,
            listsEnabled: lists,
            onReposts: header.onReposts,
          ),
      ],
    );
  }

  /// Edit profile, or Message and Follow.
  Widget? _actions(BuildContext context, {required bool blocking}) {
    if (!header.interactive) return null;
    if (header.isOwnProfile) {
      return header.onEditProfile == null
          ? null
          : AppPillButton(
              label: 'Edit profile',
              variant: AppButtonVariant.outline,
              compact: true,
              onPressed: header.onEditProfile,
            );
    }
    if (blocking) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        if (header.onMessage case final message?)
          MessageButton(handle: header.profile.handle, onPressed: message),
        if (showActions)
          Flexible(
            child: FollowButton(
              followedBy: header.followedBy,
              source: FollowSource.profile,
              primary: true,
            ),
          ),
      ],
    );
  }

  Widget _identity(
    BuildContext context, {
    required bool phone,
    required bool blocking,
  }) {
    final profile = header.profile;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nameStyle = theme.textTheme.titleLarge?.copyWith(
      fontSize: phone ? AppProfileLayout.namePhone : AppProfileLayout.nameWide,
      height: phone ? 30 / 24 : 32 / 26,
      fontWeight: AppTypeTokens.weightDisplay,
    );
    final tick = verifiedKindOf(
      brand: profile.verified,
      subscriber: profile.subscriptionVerified,
    );
    final status = profile.profileStatus.trim();
    final location = profile.location.trim();
    final website = profile.website.isEmpty
        ? null
        : parseProfileWebsite(profile.website);
    final bioLinks = [
      for (final uri in postLinks(profile.bio))
        if (uri != website?.uri) uri,
    ];
    void open(Uri uri) => _openWebsite(context, uri, header.onOpenWebsite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _part(0, [
          Semantics(
            header: true,
            // The marks sit in the name's own text flow, so at a large text
            // size they wrap with its last word.
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: profile.displayName),
                  if (tick != null) ...[
                    const TextSpan(text: '  '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: VerifiedBadge(
                        kind: tick,
                        nameStyle: nameStyle,
                        inTextSpan: true,
                      ),
                    ),
                  ],
                  if (profile.isPrivate) ...[
                    const TextSpan(text: ' '),
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: ProtectedBadge(),
                    ),
                  ],
                ],
              ),
              key: header.nameKey,
              style: nameStyle,
            ),
          ),
          // The chip drops under a handle that leaves it no room.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                '@${profile.handle}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: AppProfileLayout.handleSize,
                  height: 21 / 15,
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (showActions && header.followedBy && !blocking)
                const AppTintBadge(
                  label: 'Follows you',
                  tone: AppTintTone.neutral,
                ),
            ],
          ),
          if (status.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            AppTintBadge(label: status, maxLines: 4),
          ],
          if (profile.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              profile.bio,
              style: AppTextStyles.dzBody(theme).copyWith(
                fontSize: AppFontSize.row,
                height: 23 / 16,
                color: context.appColors.text2,
              ),
            ),
          ],
          if (profile.limitsReplies) ...[
            const SizedBox(height: AppSpacing.sm),
            const ReplyLimitsNotice(),
          ],
        ]),
        _part(1, [
          if (location.isNotEmpty || website != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: [
                if (location.isNotEmpty) _Location(location),
                if (website != null)
                  _WebsiteLink(
                    website: website,
                    onTap: header.interactive ? () => open(website.uri) : null,
                  ),
              ],
            ),
          ],
          if (profile.socialLinks.isNotEmpty || bioLinks.isNotEmpty)
            ProfileSocialLinksRow(
              socialLinks: profile.socialLinks,
              uris: bioLinks,
              interactive: header.interactive,
              onOpen: open,
            ),
        ]),
        _part(2, [
          if (blocking)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
              child: _BlockedBanner(handle: profile.handle),
            )
          else ...[
            const SizedBox(height: 6),
            _ProfileCounts(
              profile: profile,
              plansHosted: header.plansHosted ?? 0,
              onPlansHosted: header.onPlansHosted,
              interactive: header.interactive,
            ),
            if (header.commonGround case final ground?) _FollowedBy(ground),
          ],
        ]),
      ],
    );
  }

  /// A part of the header, read in its turn: the links under the text have a
  /// tap area that reaches over the line above.
  static Widget _part(double order, List<Widget> children) => Semantics(
    container: true,
    explicitChildNodes: true,
    sortKey: OrdinalSortKey(order),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}

/// The round "Message" (envelope) button of another user's profile, left of
/// Follow. Labelled for
/// screen readers ("Message @handle").
class MessageButton extends StatelessWidget {
  const MessageButton({
    super.key,
    required this.handle,
    required this.onPressed,
  });

  final String handle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: DzIcons.mail,
      tooltip: 'Message @$handle',
      outlined: true,
      glyphSize: 19,
      dimension: AppSize.pillCompact,
      onPressed: onPressed,
    );
  }
}

/// Opens a profile website outside the app (never fetched by us).
Future<void> _openWebsite(
  BuildContext context,
  Uri uri,
  void Function(Uri uri)? override,
) async {
  if (override != null) {
    override(uri);
    return;
  }
  await openExternalLink(context, uri);
}

/// Opens the share menu of the profile's link (Copy link, Share via...).
/// Only offered where the app has [ShareLinks] (see [ShareLinksScope]).
void _shareProfile(BuildContext context, String handle) {
  final links = ShareLinksScope.maybeOf(context);
  if (links == null) return;
  final box = context.findRenderObject();
  final anchor = box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : Rect.zero;
  unawaited(
    showPostShareMenu(
      context,
      url: links.profileUrl(handle),
      nativeShare: links.nativeShare,
      anchor: anchor,
      title: 'Share profile',
    ),
  );
}

/// Shown instead of the counts row when the viewer blocks this profile
/// ("hides counts links"). The overflow menu (Mute, Unblock) stays on the
/// drawing regardless.
class _BlockedBanner extends StatelessWidget {
  const _BlockedBanner({required this.handle});

  final String handle;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RelationshipCubit, RelationshipState>(
      builder: (context, state) => AppSurface(
        child: Row(
          children: [
            Expanded(
              child: Text(
                'You blocked @$handle',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            AppPillButton(
              label: 'Unblock',
              variant: AppButtonVariant.text,
              onPressed: state.isUpdating
                  ? null
                  : () => context.read<RelationshipCubit>().unblock(),
            ),
          ],
        ),
      ),
    );
  }
}
