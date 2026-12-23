import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/onboarding/data/identity_repository.dart';
import '../../../../features/onboarding/domain/handle_rules.dart';
import '../../../../features/posts/data/posts_repository.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../link_preview/link_preview_metadata.dart';

const int _kInternalPreviewCacheMax = 128;
const Duration _kInternalPreviewTtl = Duration(minutes: 5);
final _internalPreviewCache =
    <String, (DateTime, Future<LinkPreviewMetadata?>)>{};

Future<LinkPreviewMetadata?> _cachedInternalPreview(
  String cacheKey,
  Future<LinkPreviewMetadata?> Function() loader,
) {
  final now = DateTime.now();
  final hit = _internalPreviewCache.remove(cacheKey);
  if (hit != null && now.difference(hit.$1) < _kInternalPreviewTtl) {
    _internalPreviewCache[cacheKey] = hit;
    return hit.$2;
  }
  if (_internalPreviewCache.length >= _kInternalPreviewCacheMax) {
    _internalPreviewCache.remove(_internalPreviewCache.keys.first);
  }
  final future = loader().catchError((Object _) {
    _internalPreviewCache.remove(cacheKey);
    return null;
  });
  _internalPreviewCache[cacheKey] = (now, future);
  return future;
}

/// Opens an HTTP(S) link in the external browser (a new tab on web).
Future<bool> launchPostLink(Uri uri) async {
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}

class PostLinkPreview extends StatefulWidget {
  const PostLinkPreview({
    super.key,
    required this.uri,
    this.onTap,
    this.compact = false,
    this.semanticLabel,
  });

  final Uri uri;
  final VoidCallback? onTap;
  final bool compact;
  final String? semanticLabel;

  @override
  State<PostLinkPreview> createState() => _PostLinkPreviewState();
}

class _PostLinkPreviewState extends State<PostLinkPreview> {
  bool _appLink = false;
  (Uri, String?, bool)? _resolved;
  String? _handle;
  Future<LinkPreviewMetadata?>? _metadata;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant PostLinkPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri || oldWidget.compact != widget.compact) {
      _resolve();
    }
  }

  void _resolve() {
    final uri = widget.uri;
    final origin = ShareLinksScope.maybeOf(context)?.origin;
    final compact = widget.compact;
    if (_resolved == (uri, origin, compact)) return;
    _resolved = (uri, origin, compact);
    final segments = uri.pathSegments;
    _appLink = origin != null && uri.origin == origin;
    final handle =
        _appLink &&
            segments.length == 2 &&
            segments.first == 'profile' &&
            kHandlePattern.hasMatch(segments.last.toLowerCase())
        ? segments.last
        : null;
    _handle = handle;
    if (handle != null) {
      final locale = Localizations.localeOf(context).toString();
      final identityRepo = context.read<IdentityRepository?>();
      _metadata = identityRepo == null
          ? null
          : _cachedInternalPreview(
              'profile:${identityRepo.hashCode}:$handle:$compact:$locale',
              () => identityRepo.getProfile(handle: handle).then((value) {
                final name = value.displayName.isEmpty
                    ? '@${value.handle}'
                    : value.displayName;
                final title = compact
                    ? '$name · profile'
                    : value.displayName.isEmpty
                    ? '$name · dzeroth profile'
                    : '$name (@${value.handle}) · dzeroth profile';
                return (
                  title: title,
                  description: compact ? '' : _profileStats(locale, value),
                );
              }),
            );
    } else if (_appLink &&
        segments.length == 2 &&
        segments.first == 'post' &&
        RegExp(r'^\d{19}$').hasMatch(segments.last)) {
      final postsRepo = context.read<PostsRepository?>();
      _metadata = postsRepo == null
          ? null
          : _cachedInternalPreview(
              'post:${postsRepo.hashCode}:${segments.last}',
              () => postsRepo.getPost(segments.last).then((view) {
                final post = view.post;
                return (
                  title: post.hasArticle()
                      ? post.article.title
                      : post.author.displayName,
                  description: post.text,
                );
              }),
            );
    } else {
      _metadata = _appLink ? null : fetchLinkPreview(uri);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LinkPreviewMetadata?>(
    key: ValueKey(_resolved),
    future: _metadata,
    builder: (context, snapshot) => _preview(
      context,
      snapshot.connectionState == ConnectionState.done ? snapshot.data : null,
    ),
  );

  Widget _preview(BuildContext context, LinkPreviewMetadata? metadata) {
    final uri = widget.uri;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final handle = _handle;
    final fallback = handle != null
        ? '@$handle · ${widget.compact ? 'profile' : 'dzeroth profile'}'
        : uri.path.isNotEmpty && uri.path != '/'
        ? uri.path
        : uri.host;
    final title = metadata != null && metadata.title.trim().isNotEmpty
        ? metadata.title
        : fallback;
    final description = metadata?.description;
    final radius = BorderRadius.circular(widget.compact ? 12 : 14);
    final onTap =
        widget.onTap ??
        () async {
          if (await launchPostLink(uri) || !context.mounted) return;
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(const SnackBar(content: Text("Couldn't open link.")));
        };
    final card = Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: theme.brightness == Brightness.light
              ? AppPalette.linkPreviewBorderLight
              : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: widget.semanticLabel != null,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: widget.compact ? 64 : 84,
                color: AppPalette.navyDeep,
                alignment: Alignment.center,
                child: ExcludeSemantics(
                  child: _appLink
                      ? Text(
                          'D0',
                          style: AppTextStyles.dzMonogram(theme).copyWith(
                            fontSize: AppFontSize.pageTitle,
                            color: AppPalette.white,
                          ),
                        )
                      : const Icon(Icons.link, color: AppPalette.white),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 10 : 12,
                    vertical: widget.compact ? 8 : 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != uri.host) ...[
                        Text(
                          uri.host,
                          style: AppTextStyles.dzFootnote(theme),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        title,
                        style: AppTextStyles.dzButtonS(theme),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (description != null &&
                          description.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          description,
                          style: AppTextStyles.dzMeta(theme),
                          maxLines: widget.compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final label = widget.semanticLabel;
    if (label == null) return card;
    return Semantics(
      container: true,
      link: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: card,
      ),
    );
  }

  String _profileStats(String locale, identity.Profile profile) {
    final format = NumberFormat.compact(locale: locale);
    final posts = profile.postsCount.toInt();
    final followers = profile.followersCount.toInt();
    return '${format.format(posts)} ${posts == 1 ? 'post' : 'posts'} · '
        '${format.format(followers)} ${followers == 1 ? 'follower' : 'followers'}';
  }
}
