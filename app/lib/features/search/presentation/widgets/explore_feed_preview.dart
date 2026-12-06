import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/engagement/v1/engagement.pbenum.dart'
    show ShareChannel;
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/widgets/post/post_share_menu.dart';
import '../../../../shared/widgets/primitives/app_avatar.dart';
import '../../../../shared/widgets/primitives/app_menu_item_row.dart';
import '../../../engagement/domain/engagement_entry.dart';
import '../../../engagement/domain/engagement_feature_flag.dart';
import '../../../engagement/domain/share_count_feature_flag.dart';
import '../../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../../engagement/presentation/engagement_error_messages.dart';
import '../../domain/explore_media.dart';
import '../bloc/explore_feed_cubit.dart';
import '../bloc/explore_feed_state.dart';
import 'explore_feed_tile.dart' show exploreEntryIsSensitive;

/// The widest the preview's card and menu grow, in dp.
const double kExplorePreviewMaxWidth = 360;

/// The most of the screen's height the picture may take; the menu under it
/// keeps the rest (and scrolls when a small phone or large text leaves less).
const double kExplorePreviewMediaHeightShare = 0.42;

/// How long the preview takes to appear and go (none with reduced motion).
const Duration kExplorePreviewDuration = Duration(milliseconds: 150);

/// What the viewer picked in the preview's menu.
enum _PreviewChoice { like, share, profile, repost, notInterested }

/// A pick, with where the item sat (the share menu hangs from it on a tablet).
class _Pick {
  const _Pick(this.choice, this.anchor);

  final _PreviewChoice choice;
  final Rect anchor;
}

/// The long-press preview of an Explore tile: the post's picture over a
/// blurred, dimmed screen, with its author and a menu under it: Like (Unlike
/// when liked), Share, View profile, Repost (Undo repost when reposted) and
/// Not interested.
///
/// Like and Repost exist only with the `engagement` flag, and act through the
/// session's [EngagementCubit] (optimistic, one idempotency key per intent,
/// rolled back on failure); a failure is told in a snackbar. Share opens the
/// post's share menu and needs [ShareLinksScope] (as on every post card).
/// View profile opens the author's profile. Not interested only hides the tile
/// ([ExploreFeedCubit.hide]): local, nothing is asked or stored.
///
/// Back, a tap outside or any item closes it. A video shows its still with a
/// mute glyph (the preview never plays); a sensitive one is a placeholder,
/// its picture never fetched. Opening gives one light haptic tick.
///
/// The returned future completes once the chosen action has been started.
Future<void> showExploreFeedPreview(
  BuildContext context, {
  required ExploreFeedEntry entry,
  required ExploreFeedCubit cubit,
}) async {
  final post = entry.post;
  final target = engagementTargetId(post.post);
  // Everything the context is needed for is read before the first await: the
  // grid under it may be gone by the time the viewer picks an item.
  final engagement =
      target.isNotEmpty && featureEnabledSnapshot(context, kFeatureEngagement)
      ? context.read<EngagementCubit>()
      : null;
  final shown = EngagementEntry.fromView(post);
  var current = shown;
  final overlay = engagement?.state.entries[target];
  if (overlay != null && overlay.matches(post)) current = overlay;
  final links = target.isEmpty ? null : ShareLinksScope.maybeOf(context);
  final shareCountOn = featureEnabledSnapshot(context, kFeatureShareCount);
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final authorId = post.post.author.userId;
  final canOpenProfile = authorId.isNotEmpty && !isUnavailableUserId(authorId);

  unawaited(HapticFeedback.selectionClick());
  final pick = await showGeneralDialog<_Pick>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close preview',
    barrierColor: Colors.transparent,
    transitionDuration: reduceMotion ? Duration.zero : kExplorePreviewDuration,
    pageBuilder: (context, _, _) => _ExploreFeedPreview(
      entry: entry,
      liked: current.liked,
      reposted: current.reposted,
      canEngage: engagement != null,
      canShare: links != null,
      canOpenProfile: canOpenProfile,
    ),
    transitionBuilder: (context, animation, _, child) {
      if (reduceMotion) return child;
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      );
    },
  );
  if (pick == null) return;
  switch (pick.choice) {
    case _PreviewChoice.like:
      await _engage(
        engagement!,
        messenger,
        target,
        () => engagement.setLiked(target, liked: !current.liked, shown: shown),
      );
    case _PreviewChoice.repost:
      await _engage(
        engagement!,
        messenger,
        target,
        () => engagement.setReposted(
          target,
          reposted: !current.reposted,
          shown: shown,
        ),
      );
    case _PreviewChoice.share:
      if (!context.mounted) return;
      await showPostShareMenu(
        context,
        url: links!.postUrl(target),
        nativeShare: links.nativeShare,
        anchor: pick.anchor,
        // Called only after the link was copied or the share sheet reported
        // a completed share.
        onShared: engagement != null && shareCountOn
            ? (choice) => unawaited(
                engagement.recordShare(
                  target,
                  choice == PostShareChoice.copyLink
                      ? ShareChannel.SHARE_CHANNEL_COPY_LINK
                      : ShareChannel.SHARE_CHANNEL_SHARE_SHEET,
                  shown: current,
                ),
              )
            : null,
      );
    case _PreviewChoice.profile:
      unawaited(router.push(AppRouter.profileByIdPath(authorId)));
    case _PreviewChoice.notInterested:
      cubit.hide(entry.tile.postId);
  }
}

/// Runs a like or repost, then tells a failure in a snackbar: no card of the
/// target is on screen to do it (as on Home), and the cubit never retries.
Future<void> _engage(
  EngagementCubit engagement,
  ScaffoldMessengerState messenger,
  String target,
  Future<void> Function() act,
) async {
  await act();
  final failure = engagement.state.failure;
  // A card of the same target on screen may have told it already.
  if (failure == null || failure.postId != target) return;
  if (messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            engagementErrorMessage(failure.error, action: failure.action),
          ),
        ),
      );
  }
  engagement.failureShown();
}

/// The dimmed, blurred screen with the card and its menu in the middle.
class _ExploreFeedPreview extends StatelessWidget {
  const _ExploreFeedPreview({
    required this.entry,
    required this.liked,
    required this.reposted,
    required this.canEngage,
    required this.canShare,
    required this.canOpenProfile,
  });

  final ExploreFeedEntry entry;
  final bool liked;
  final bool reposted;
  final bool canEngage;
  final bool canShare;
  final bool canOpenProfile;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Post preview',
      child: Stack(
        fit: StackFit.expand,
        children: [
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: const ColoredBox(color: AppPalette.photoScrim),
          ),
          // A tap on the dimmed screen, anywhere but on the card or the menu
          // (under the status and gesture bars too), closes it.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: close,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.max(
                        0,
                        constraints.maxHeight - 2 * AppSpacing.md,
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: kExplorePreviewMaxWidth,
                        ),
                        // The card's own taps close nothing.
                        child: GestureDetector(
                          onTap: () {},
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _PreviewCard(
                                key: const ValueKey('explore-feed-preview'),
                                entry: entry,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              _PreviewMenu(
                                liked: liked,
                                reposted: reposted,
                                canEngage: canEngage,
                                canShare: canShare,
                                canOpenProfile: canOpenProfile,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The author row over the picture.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({super.key, required this.entry});

  final ExploreFeedEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final author = entry.post.post.author;
    final name = author.displayName.trim();
    final handle = author.handle.trim();
    return Material(
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(AppRadius.postMedia),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.smd,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                AppAvatar(
                  url: author.avatarUrl,
                  radius: AppSpacing.smd + AppSpacing.xs,
                  name: name.isNotEmpty ? name : handle,
                ),
                const SizedBox(width: AppSpacing.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (name.isNotEmpty)
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      if (handle.isNotEmpty)
                        Text(
                          '@$handle',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _PreviewMedia(entry: entry),
        ],
      ),
    );
  }
}

/// The picture: 3:4 like the tile, but never taller than the share of the
/// screen the menu can spare.
class _PreviewMedia extends StatelessWidget {
  const _PreviewMedia({required this.entry});

  final ExploreFeedEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final media = entry.tile.media;
    final video = entry.tile.kind == ExploreMediaKind.video;
    final sensitive = exploreEntryIsSensitive(entry);
    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = MediaQuery.sizeOf(context).height;
        final height = math.min(
          constraints.maxWidth * 4 / 3,
          screen * kExplorePreviewMediaHeightShare,
        );
        final px =
            (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                .ceil();
        return SizedBox(
          height: height,
          child: ColoredBox(
            color: colors.surfaceContainerHigh,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (sensitive)
                  const Center(child: Icon(Icons.visibility_off_outlined))
                else
                  CachedNetworkImage(
                    imageUrl: media.thumbUrl,
                    cacheKey: stableMediaCacheKey(media.thumbUrl),
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    memCacheWidth: px > 0 ? px : null,
                    placeholder: (_, _) =>
                        ColoredBox(color: colors.surfaceContainerHigh),
                    errorWidget: (_, _, _) => ColoredBox(
                      color: colors.surfaceContainerHigh,
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                // The preview never plays: say the video is silent here.
                if (video)
                  PositionedDirectional(
                    bottom: AppSpacing.sm,
                    end: AppSpacing.sm,
                    child: Semantics(
                      label: 'Video preview, muted',
                      child: const CircleAvatar(
                        radius: 14,
                        backgroundColor: AppPalette.photoScrim,
                        child: Icon(
                          Icons.volume_off,
                          size: 16,
                          color: AppColors.onPhotoBackground,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The items under the card, each at least 48 dp tall.
class _PreviewMenu extends StatelessWidget {
  const _PreviewMenu({
    required this.liked,
    required this.reposted,
    required this.canEngage,
    required this.canShare,
    required this.canOpenProfile,
  });

  final bool liked;
  final bool reposted;
  final bool canEngage;
  final bool canShare;
  final bool canOpenProfile;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(AppRadius.postMedia),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canEngage)
            _MenuItem(
              choice: _PreviewChoice.like,
              icon: liked ? Icons.favorite : Icons.favorite_border,
              label: liked ? 'Unlike' : 'Like',
            ),
          if (canShare)
            const _MenuItem(
              choice: _PreviewChoice.share,
              icon: Icons.ios_share,
              label: 'Share',
            ),
          if (canOpenProfile)
            const _MenuItem(
              choice: _PreviewChoice.profile,
              icon: Icons.person_outline,
              label: 'View profile',
            ),
          if (canEngage)
            _MenuItem(
              choice: _PreviewChoice.repost,
              icon: Icons.repeat,
              label: reposted ? 'Undo repost' : 'Repost',
            ),
          const _MenuItem(
            choice: _PreviewChoice.notInterested,
            icon: Icons.not_interested,
            label: 'Not interested',
          ),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.choice,
    required this.icon,
    required this.label,
  });

  final _PreviewChoice choice;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    void pick() =>
        Navigator.of(context).pop(_Pick(choice, targetRectOf(context)));
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: pick,
      child: InkWell(
        onTap: pick,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: AppMenuItemRow(icon: icon, label: label),
        ),
      ),
    );
  }
}
