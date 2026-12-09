import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/session/user_ids.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import '../../../../../shared/format/relative_time.dart';
import '../../../../../shared/widgets/post/card/post_card.dart';
import '../../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../../shared/widgets/user/verified_badge.dart';
import '../../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../../domain/search_query.dart';
import '../../../domain/search_results_tab.dart';
import '../../../domain/search_routes.dart';
import 'search_directory_tabs.dart';

class SearchResultsPhoneFilters extends StatelessWidget {
  const SearchResultsPhoneFilters({
    super.key,
    required this.followingEnabled,
    required this.fromFollowing,
    required this.onChanged,
  });

  final bool followingEnabled;
  final bool fromFollowing;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 7,
      ),
      child: Row(
        children: [
          PopupMenuButton<bool>(
            tooltip: kSearchFollowingFilterLabel,
            initialValue: fromFollowing,
            onSelected: onChanged,
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: false,
                child: Text(kSearchFromAnyoneLabel),
              ),
              PopupMenuItem(
                value: true,
                enabled: followingEnabled,
                child: const Text(kSearchFromFollowingLabel),
              ),
            ],
            child: _FilterChipLabel(
              fromFollowing
                  ? kSearchFromFollowingLabel
                  : kSearchFromAnyoneLabel,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          PopupMenuButton<void>(
            tooltip: 'Filter posts by area',
            itemBuilder: (context) => const [
              PopupMenuItem(
                enabled: false,
                child: Text('Area filtering is unavailable'),
              ),
            ],
            child: const _FilterChipLabel('In your area'),
          ),
        ],
      ),
    );
  }
}

class _FilterChipLabel extends StatelessWidget {
  const _FilterChipLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.smd),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: light
                  ? AppPalette.searchFilterOutline
                  : theme.colorScheme.outline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTextStyles.dzCount(theme).copyWith(color: ink),
              ),
              const SizedBox(width: 6),
              DzIcon(
                DzIcons.chevronDown,
                size: 12,
                strokeWidth: 2.6,
                color: ink,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SearchResultsPhonePeople extends StatelessWidget {
  const SearchResultsPhonePeople({super.key, required this.people});

  final Iterable<graph.UserListItem> people;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final muted = light
        ? AppPostDetail.mutedLight
        : theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 6),
          child: Semantics(
            header: true,
            child: Text(
              'PEOPLE',
              style: AppTextStyles.dzCount(theme).copyWith(
                color: muted,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                height: 16 / 13,
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in people)
                Builder(
                  builder: (context) {
                    final user = applyUserSummaryOverlay(
                      item.user,
                      watchUserSummary(context, item.user.userId),
                    );
                    return Material(
                      key: ValueKey('search-preview-${user.userId}'),
                      color: light
                          ? AppPalette.white
                          : theme.colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: AppPostDetail.rule(context)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () =>
                            context.push(AppRouter.profilePath(user.handle)),
                        child: SizedBox(
                          width: 130,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 13,
                            ),
                            child: Column(
                              spacing: 4,
                              children: [
                                _SearchAvatar(
                                  url: user.avatarUrl,
                                  name: user.displayName,
                                  diameter: 48,
                                  fontSize: 16,
                                ),
                                _cardName(theme, light, user),
                                Text(
                                  '@${user.handle}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.dzFootnote(theme)
                                      .copyWith(color: muted, height: 15 / 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The card's name, then the verified tick; the name gives way first.
  static Widget _cardName(
    ThemeData theme,
    bool light,
    common.AuthorSnapshot user,
  ) {
    final verified = verifiedKindOf(
      brand: user.verified,
      subscriber: user.subscriptionVerified,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            user.displayName.isEmpty ? '@${user.handle}' : user.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.dzButtonS(theme).copyWith(
              color: light ? AppPostDetail.inkLight : null,
              height: 17 / 14,
            ),
          ),
        ),
        if (verified != null) ...[
          const SizedBox(width: AppSpacing.xs),
          VerifiedBadge(kind: verified),
        ],
      ],
    );
  }
}

class SearchResultsPhonePost extends StatelessWidget {
  const SearchResultsPhonePost({
    super.key,
    required this.view,
    required this.onOpen,
    required this.match,
  });

  final posts.PostView view;
  final VoidCallback onOpen;
  final RegExp match;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final scheme = theme.colorScheme;
    final ink = light ? AppPostDetail.inkLight : scheme.onSurface;
    final muted = light ? AppPostDetail.mutedLight : scheme.onSurfaceVariant;
    final post = view.post;
    final author = applyUserSummaryOverlay(
      post.author,
      watchUserSummary(context, post.author.userId),
    );
    final handle = '@${author.handle}';
    final name = author.displayName.isEmpty ? handle : author.displayName;
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final created = post.hasCreatedAt() ? post.createdAt.toDateTime() : null;
    final now = DateTime.now();
    final metadata = TextSpan(
      text: author.displayName.isEmpty ? '' : ' $handle',
      style: TextStyle(color: muted),
      children: [
        if (created != null)
          TextSpan(
            text: ' · ${formatRelativeTime(created, now)}',
            semanticsLabel: ', ${formatRelativeTimeSpoken(created, now)}',
          ),
      ],
    );
    final bodyStyle = AppTextStyles.dzTab(theme)
        .copyWith(color: ink, fontWeight: FontWeight.w400, height: 21 / 15);
    final text = post.text.isEmpty && post.hasArticle()
        ? post.article.title
        : post.text;
    return InkWell(
      onTap: onOpen,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppPostDetail.rule(context))),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SearchAvatar(
                url: author.avatarUrl,
                name: name,
                diameter: 40,
                fontSize: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: bodyStyle.copyWith(height: 19 / 15),
                        children: [
                          TextSpan(
                            text: name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (verified != null)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: AppSpacing.xs,
                                ),
                                child: VerifiedBadge(kind: verified),
                              ),
                            ),
                          metadata,
                        ],
                      ),
                    ),
                    if (text.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      PostRichText(
                        text: text,
                        mentions: post.mentions,
                        style: bodyStyle,
                        highlight: (
                          pattern: match,
                          fill: light
                              ? AppThread.highlight
                              : scheme.primaryContainer,
                          ink: light
                              ? AppPalette.tealText
                              : scheme.onPrimaryContainer,
                        ),
                        hashtagSearch: true,
                        onHashtagTap: (tag) => context.push(
                          searchResultsLocation(
                            SearchQuery.parse('#$tag').canonical,
                            tab: SearchResultsTab.top.queryValue,
                          ),
                        ),
                        onOpenMention: (userId, _) {
                          if (userId.isNotEmpty &&
                              !isUnavailableUserId(userId)) {
                            context.push(AppRouter.profileByIdPath(userId));
                          }
                        },
                        onOpenLink: (uri) {
                          final messenger = ScaffoldMessenger.of(context);
                          unawaited(
                            launchPostLink(uri).then((opened) {
                              if (!opened && messenger.mounted) {
                                messenger
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    const SnackBar(
                                      content: Text("Couldn't open link."),
                                    ),
                                  );
                              }
                            }),
                          );
                        },
                      ),
                    ],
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

class _SearchAvatar extends StatelessWidget {
  const _SearchAvatar({
    required this.url,
    required this.name,
    required this.diameter,
    required this.fontSize,
  });

  final String url;
  final String name;
  final double diameter;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final tints = AppPalette.searchAvatarTints;
    return AppAvatar(
      url: url,
      name: name,
      radius: diameter / 2,
      fallbackFontSize: fontSize,
      fallbackTint: tints[avatarTintIndex(name, tintCount: tints.length)],
    );
  }
}
