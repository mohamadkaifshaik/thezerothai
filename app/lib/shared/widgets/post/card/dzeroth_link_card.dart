import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/articles/domain/articles_repository.dart';
import '../../../../features/beacons/domain/beacon_labels.dart';
import '../../../../features/beacons/presentation/widgets/cards/plan_view_builder.dart';
import '../../../../features/communities/data/communities_repository.dart';
import '../../../../features/communities/domain/community_look.dart';
import '../../../../features/communities/presentation/widgets/community_avatar.dart';
import '../../../../features/engagement/presentation/widgets/post_engagement_bar.dart'
    show quotePreviewOf;
import '../../../../features/graph/data/graph_repository.dart';
import '../../../../features/lists/data/lists_repository.dart';
import '../../../../features/media/domain/video_edit.dart' show VideoLabel;
import '../../../../features/onboarding/data/identity_repository.dart';
import '../../../../features/posts/data/posts_repository.dart';
import '../../../../features/stories/domain/stories_feature_flag.dart';
import '../../../../features/stories/domain/story_labels.dart';
import '../../../../features/stories/presentation/widgets/full_story_pill.dart';
import '../../../../features/stories/presentation/widgets/post_context.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart'
    as communities;
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as lists;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../format/view_count.dart';
import '../../primitives/display/app_avatar.dart';
import '../../primitives/display/app_network_image.dart';
import '../../primitives/display/app_tile_icon.dart';
import '../../primitives/display/dz_mark.dart';
import '../../user/verified_badge.dart';
import '../link_preview/open_link.dart';
import 'embedded_post_card.dart';
import 'post_attachment_frame.dart';

/// A link to this app inside a post, drawn as what it leads to: the post with
/// its author, words and photos, a person, a community, a list, a plan or an
/// article. The web address is left out: it is our own and says nothing.
///
/// While that loads, and where it can't be read (gone, a block, offline), the
/// logo stands in with what kind of link it is. [compact] is for a narrow
/// place (a reply, inside another card): a post is then one short row too.
class DzerothLinkCard extends StatelessWidget {
  const DzerothLinkCard({
    super.key,
    required this.uri,
    required this.onTap,
    this.compact = false,
  });

  /// A link to our own origin.
  final Uri uri;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final path = inAppPathOf(uri);
    return switch (path == null ? const <String>[] : uri.pathSegments) {
      ['post', final id, ...] => _PostLink(
        id: id,
        onTap: onTap,
        compact: compact,
      ),
      ['profile', final handle] => _ProfileLink(handle: handle, onTap: onTap),
      ['communities', final id] => _CommunityLink(id: id, onTap: onTap),
      ['lists', final id] => _ListLink(id: id, onTap: onTap),
      ['plans', final id] => _PlanLink(id: id, onTap: onTap),
      ['articles', final id, ...] => _ArticleLink(id: id, onTap: onTap),
      ['rankings', 'creator', final handle, ...] => _LinkRow(
        leading: const _Glyph(DzIcons.trophy),
        title: "@$handle's rank",
        line: 'Rankings',
        onTap: onTap,
      ),
      ['rankings', ...] => _LinkRow(
        leading: const _Glyph(DzIcons.trophy),
        title: 'Top creators',
        line: 'Rankings',
        onTap: onTap,
      ),
      _ => _LogoCard(title: 'dzeroth', line: uri.host, onTap: onTap),
    };
  }
}

// What the cards read, by what was read and through which repository. Kept a
// few minutes, so scrolling back to a post asks nothing.
const int _kCacheMax = 128;
const Duration _kCacheTtl = Duration(minutes: 5);
final _cache = <String, _Entry>{};

class _Entry {
  _Entry(this.at, this.future, this.value);

  final DateTime at;
  final Future<Object> future;

  /// The answer once it came. Drawn in the first frame: a card that started
  /// small and grew would move the page while someone scrolls up to it.
  Object? value;
}

/// Sign-out or a switch of account: a card was read as the previous account
/// and can hold a followers-only post's text.
void forgetInternalLinkPreviews() => _cache.clear();

_Entry _read(String key, Future<Object> Function() load) {
  final now = DateTime.now();
  final hit = _cache.remove(key);
  if (hit != null && now.difference(hit.at) < _kCacheTtl) {
    return _cache[key] = hit;
  }
  if (_cache.length >= _kCacheMax) _cache.remove(_cache.keys.first);
  // An old answer stays on screen while it is read again.
  final entry = _Entry(now, load(), hit?.value);
  _cache[key] = entry;
  entry.future.then<void>(
    (value) => entry.value = value,
    onError: (Object error) {
      // Gone is an answer; anything else is asked again next time.
      entry.value = null;
      if (error is! NotFoundException && identical(_cache[key], entry)) {
        _cache.remove(key);
      }
    },
  );
  return entry;
}

/// Reads one thing through the repository [R] and draws it with [builder];
/// before that, and when it can't be read, the logo with [kind].
class _Linked<R extends Object, T extends Object> extends StatefulWidget {
  const _Linked({
    super.key,
    required this.id,
    required this.kind,
    required this.load,
    required this.builder,
    required this.onTap,
    this.otherwise,
  });

  final String id;

  /// "post": what the logo card calls it.
  final String kind;
  final Future<T> Function(R repository, String id) load;
  final Widget Function(BuildContext context, T value) builder;
  final VoidCallback onTap;

  /// Drawn instead of the logo card.
  final Widget Function(BuildContext context, {required bool gone})? otherwise;

  @override
  State<_Linked<R, T>> createState() => _LinkedState<R, T>();
}

class _LinkedState<R extends Object, T extends Object>
    extends State<_Linked<R, T>> {
  _Entry? _entry;

  @override
  void initState() {
    super.initState();
    final repository = context.read<R?>();
    if (repository == null) return;
    _entry = _read(
      '${widget.kind}:${identityHashCode(repository)}:${widget.id}',
      () => widget.load(repository, widget.id),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Object>(
    future: _entry?.future,
    initialData: _entry?.value,
    builder: (context, snapshot) {
      final value = snapshot.hasError ? null : snapshot.data;
      if (value is T) return widget.builder(context, value);
      if (widget.otherwise case final otherwise?) {
        return otherwise(context, gone: snapshot.error is NotFoundException);
      }
      return _LogoCard(
        title: 'dzeroth ${widget.kind}',
        line: snapshot.error is NotFoundException
            ? "This ${widget.kind} isn't available"
            : _entry != null && !snapshot.hasError
            ? 'Loading…'
            : 'Tap to open',
        onTap: widget.onTap,
      );
    },
  );
}

/// A post known by its id, read as the link cards read theirs: [builder] gets
/// it as a quote would show it, or null while it loads, when it can't be read
/// and, with `gone`, when the viewer may not see it (deleted, a block, a
/// protected account).
class LinkedPost extends StatelessWidget {
  const LinkedPost({super.key, required this.id, required this.builder});

  final String id;
  final Widget Function(
    BuildContext context,
    pb.EmbeddedPost? post, {
    required bool gone,
  })
  builder;

  @override
  Widget build(BuildContext context) => _Linked<PostsRepository, pb.PostView>(
    key: ValueKey(id),
    id: id,
    kind: 'post',
    onTap: () {},
    load: (repository, id) => repository.getPost(id),
    builder: (context, view) {
      final post = _PostLink._snapshotOf(view);
      return _PostLink._hidden(context, post) == null
          ? builder(context, post, gone: false)
          : builder(context, null, gone: true);
    },
    otherwise: (context, {required gone}) => builder(context, null, gone: gone),
  );
}

class _PostLink extends StatelessWidget {
  const _PostLink({
    required this.id,
    required this.onTap,
    required this.compact,
  });

  final String id;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => _Linked<PostsRepository, pb.PostView>(
    key: ValueKey(id),
    id: id,
    kind: 'post',
    onTap: onTap,
    load: (repository, id) => repository.getPost(id),
    builder: (context, view) {
      final post = _snapshotOf(view);
      final hidden = _hidden(context, post);
      if (!compact || hidden != null) {
        return EmbeddedPostCard(
          embedded: post,
          placeholder: hidden,
          spokenAs: 'Post',
          onTap: hidden == null ? onTap : null,
          storyPill: _scamPill(context, post),
          contextCard: _contextCard(context, post),
          spokenContext: _contextCard(context, post) == null
              ? null
              : StoryLeadCard.spoken(post.story),
        );
      }
      final author = post.author;
      final name = author.displayName.isEmpty
          ? '@${author.handle}'
          : author.displayName;
      return _LinkRow(
        leading: PostPicture(post: post, size: _LinkRow.leadingSize),
        title: name,
        tick: verifiedKindOf(
          brand: author.verified,
          subscriber: author.subscriptionVerified,
        ),
        line: post.hasArticle()
            ? post.article.title
            : post.text.isNotEmpty
            ? post.text
            : spokenMedia(post.media) == null
            ? 'Post'
            : 'Post ${spokenMedia(post.media)}',
        kind: 'Post',
        onTap: onTap,
      );
    },
  );

  /// The post as a quote of it shows it, with the labels a reader must see.
  static pb.EmbeddedPost _snapshotOf(pb.PostView view) {
    final post = view.post;
    final snapshot = quotePreviewOf(view);
    if (identical(snapshot, post.embedded)) return snapshot;
    if (post.hasStory()) snapshot.story = post.story;
    return snapshot
      ..madeWithAi = post.madeWithAi
      ..paidPartnership = post.paidPartnership
      ..contentLabel = post.contentLabel;
  }

  /// Why the post is not shown: the viewer blocks or mutes its author (what
  /// this device already knows, no read).
  static EmbedPlaceholder? _hidden(BuildContext context, pb.EmbeddedPost post) {
    if (post.unavailable) return EmbedPlaceholder.unavailable;
    final relationship = context.read<GraphRepository?>()?.cached(
      post.author.userId,
    );
    if (relationship == null) return null;
    if (relationship.blocking) return EmbedPlaceholder.blocked;
    if (relationship.muting) return EmbedPlaceholder.muted;
    return null;
  }

  static bool _storyOn(BuildContext context, pb.EmbeddedPost post) {
    try {
      return post.hasStory() && isFeatureEnabled(context, kFeatureFullStory);
    } on ProviderNotFoundException {
      return false;
    }
  }

  /// Nor the context readers added: the post itself opens the full story.
  Widget? _contextCard(BuildContext context, pb.EmbeddedPost post) {
    if (!_storyOn(context, post) ||
        !PostContext.shows(post.story, canRate: false)) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: StoryLeadCard(summary: post.story, maxLines: 3, onTap: onTap),
    );
  }

  /// A link must not launder a scam warning: the card carries it.
  Widget? _scamPill(BuildContext context, pb.EmbeddedPost post) {
    if (!_storyOn(context, post) || !storyIsScam(post.story)) return null;
    return Padding(
      // The pill's own tap slop already adds space above it.
      padding: const EdgeInsets.only(
        top: AppSpacing.sm - FullStoryPill.hitSlop,
      ),
      child: FullStoryPill(summary: post.story, onTap: onTap),
    );
  }
}

class _ProfileLink extends StatelessWidget {
  const _ProfileLink({required this.handle, required this.onTap});

  final String handle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _Linked<IdentityRepository, identity.Profile>(
        key: ValueKey(handle),
        id: handle,
        kind: 'profile',
        onTap: onTap,
        load: (repository, handle) => repository.getProfile(handle: handle),
        builder: (context, profile) {
          final name = profile.displayName.isEmpty
              ? '@${profile.handle}'
              : profile.displayName;
          final followers = profile.followersCount.toInt();
          return _LinkRow(
            leading: AppAvatar(
              url: profile.avatarThumbUrl,
              radius: _LinkRow.leadingSize / 2,
              name: name,
            ),
            title: name,
            tick: verifiedKindOf(
              brand: profile.verified,
              subscriber: profile.subscriptionVerified,
            ),
            line: [
              if (profile.displayName.isNotEmpty) '@${profile.handle}',
              '${formatCompactCount(followers)} '
                  '${followers == 1 ? 'follower' : 'followers'}',
            ].join(' · '),
            kind: 'Profile',
            onTap: onTap,
          );
        },
      );
}

class _CommunityLink extends StatelessWidget {
  const _CommunityLink({required this.id, required this.onTap});

  final String id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _Linked<CommunitiesRepository, communities.Community>(
        key: ValueKey(id),
        id: id,
        kind: 'community',
        onTap: onTap,
        load: (repository, id) => repository
            // A card is not a visit: nothing else learns of it.
            .getCommunity(id, publishIf: () => false)
            .then((r) => r.community),
        builder: (context, community) {
          final members = community.memberCount.toInt();
          return _LinkRow(
            leading: CommunityAvatar(
              url: community.avatarThumbUrl,
              scene: communityScene(community),
              size: _LinkRow.leadingSize,
            ),
            title: community.name,
            line:
                'Community · ${formatCompactCount(members)} '
                '${members == 1 ? 'member' : 'members'}',
            onTap: onTap,
          );
        },
      );
}

class _ListLink extends StatelessWidget {
  const _ListLink({required this.id, required this.onTap});

  final String id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _Linked<ListsRepository, lists.ListInfo>(
        key: ValueKey(id),
        id: id,
        kind: 'list',
        onTap: onTap,
        load: (repository, id) =>
            repository.getList(id, publishIf: () => false),
        builder: (context, list) => _LinkRow(
          leading: const _Glyph(DzIcons.list),
          title: list.name,
          line: [
            'List',
            '${formatCompactCount(list.memberCount)} '
                '${list.memberCount == 1 ? 'person' : 'people'}',
            if (list.owner.handle.isNotEmpty) '@${list.owner.handle}',
          ].join(' · '),
          onTap: onTap,
        ),
      );
}

class _PlanLink extends StatelessWidget {
  const _PlanLink({required this.id, required this.onTap});

  final String id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PlanViewBuilder(
    beaconId: id,
    builder: (context, view, {required loading}) {
      if (view == null) {
        return _LogoCard(
          title: 'dzeroth plan',
          line: loading ? 'Loading…' : 'Tap to open',
          onTap: onTap,
        );
      }
      final plan = view.beacon;
      return _LinkRow(
        leading: const _Glyph(DzIcons.plans),
        title: plan.title,
        line: [
          'Plan',
          planWhenText(
            plan.startAt.toDateTime().toLocal(),
            use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
          ),
          if (plan.venue.isNotEmpty) plan.venue,
        ].join(' · '),
        onTap: onTap,
      );
    },
  );
}

class _ArticleLink extends StatelessWidget {
  const _ArticleLink({required this.id, required this.onTap});

  final String id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _Linked<ArticlesRepository, ArticleRecord>(
        key: ValueKey(id),
        id: id,
        kind: 'article',
        onTap: onTap,
        load: (repository, id) => repository.get(id),
        builder: (context, article) {
          final title = article.draft.title.trim();
          final author = article.authorName.isNotEmpty
              ? article.authorName
              : article.authorHandle.isNotEmpty
              ? '@${article.authorHandle}'
              : '';
          return _LinkRow(
            leading: article.coverUrl.isNotEmpty
                ? _Photo(article.coverUrl)
                : const _Glyph(DzIcons.document),
            title: title.isEmpty ? 'Untitled article' : title,
            line: author.isEmpty ? 'Article' : 'Article by $author',
            onTap: onTap,
          );
        },
      );
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.icon);

  final DzIconData icon;

  @override
  Widget build(BuildContext context) =>
      AppTileIcon(icon: icon, size: _LinkRow.leadingSize);
}

/// A post's picture in a small place: its first photo or the still of its
/// video, else its author. A video marked as sensitive shows none of itself,
/// as where it plays.
class PostPicture extends StatelessWidget {
  const PostPicture({super.key, required this.post, required this.size});

  final pb.EmbeddedPost post;
  final double size;

  @override
  Widget build(BuildContext context) {
    final author = post.author;
    final media = post.media.firstOrNull;
    if (media == null || media.thumbUrl.isEmpty) {
      return AppAvatar(
        url: author.avatarUrl,
        radius: size / 2,
        name: author.displayName.isEmpty
            ? '@${author.handle}'
            : author.displayName,
      );
    }
    if (VideoLabel.warnings(media.videoLabels).isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.thumb),
        child: SizedBox.square(
          dimension: size,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: const Center(child: DzIcon(DzIcons.eyeOff, size: 20)),
          ),
        ),
      );
    }
    final photo = _Photo(media.thumbUrl, size: size);
    if (!media.contentType.startsWith('video/')) return photo;
    return Stack(
      alignment: Alignment.center,
      children: [
        photo,
        const DecoratedBox(
          decoration: BoxDecoration(
            color: AppPalette.photoScrim,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xs),
            child: DzIcon(DzIcons.play, size: 16, color: AppPalette.white),
          ),
        ),
      ],
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo(this.url, {this.size = _LinkRow.leadingSize});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.thumb),
    child: SizedBox.square(
      dimension: size,
      child: AppNetworkImage(
        url,
        expand: true,
        decodeWidth: (size * 2 * MediaQuery.devicePixelRatioOf(context))
            .round(),
      ),
    ),
  );
}

/// One short row: a picture, a name and a line about it.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.leading,
    required this.title,
    required this.line,
    required this.onTap,
    this.tick,
    this.kind,
  });

  static const double leadingSize = 44;

  final Widget leading;
  final String title;
  final String line;
  final VoidCallback onTap;
  final VerifiedKind? tick;

  /// Spoken first where [line] does not say what the link leads to.
  final String? kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = AppTextStyles.dzButtonS(theme);
    return _LinkFrame(
      label: [?kind, title, ?tick?.label, line].join(', '),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.smd),
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppSpacing.smd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                      ),
                      if (tick != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        VerifiedBadge(kind: tick!, nameStyle: titleStyle),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.dzMeta(theme),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The logo with what kind of link it is.
class _LogoCard extends StatelessWidget {
  const _LogoCard({
    required this.title,
    required this.line,
    required this.onTap,
  });

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _LinkRow(
    leading: const ExcludeSemantics(child: DzLogo(size: _LinkRow.leadingSize)),
    title: title,
    line: line,
    onTap: onTap,
  );
}

class _LinkFrame extends StatelessWidget {
  const _LinkFrame({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    link: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: PostAttachmentFrame(onTap: onTap, child: child),
  );
}
