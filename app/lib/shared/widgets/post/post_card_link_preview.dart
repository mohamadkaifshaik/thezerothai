part of 'post_card.dart';

Uri? _standaloneLink(String text) {
  final spans = parsePostText(text.trim(), const []);
  return spans.length == 1 ? spans.single.url : null;
}

class _PostLinkPreview extends StatefulWidget {
  const _PostLinkPreview({super.key, required this.uri, required this.onTap});

  final Uri uri;
  final VoidCallback onTap;

  @override
  State<_PostLinkPreview> createState() => _PostLinkPreviewState();
}

class _PostLinkPreviewState extends State<_PostLinkPreview> {
  bool _appLink = false;
  String? _handle;
  Future<identity.Profile>? _profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveProfile();
  }

  @override
  void didUpdateWidget(covariant _PostLinkPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri) _resolveProfile();
  }

  void _resolveProfile() {
    final uri = widget.uri;
    final origin = ShareLinksScope.maybeOf(context)?.origin;
    final segments = uri.pathSegments;
    _appLink = origin != null && uri.origin == origin;
    final handle =
        _appLink &&
            segments.length == 2 &&
            segments.first == 'profile' &&
            kHandlePattern.hasMatch(segments.last.toLowerCase())
        ? segments.last
        : null;
    if (handle == _handle) return;
    _handle = handle;
    _profile = handle == null
        ? null
        : context.read<IdentityRepository?>()?.getProfile(handle: handle);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<identity.Profile>(
    future: _profile,
    builder: (context, snapshot) => _preview(
      context,
      snapshot.connectionState == ConnectionState.done ? snapshot.data : null,
    ),
  );

  Widget _preview(BuildContext context, identity.Profile? profile) {
    final uri = widget.uri;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final handle = profile?.handle ?? _handle;
    final profileName = profile?.displayName;
    final title = handle != null
        ? '${profileName == null || profileName.isEmpty ? '@$handle' : '$profileName (@$handle)'} · dzeroth profile'
        : uri.path.isNotEmpty && uri.path != '/'
        ? uri.path
        : uri.host;
    final radius = BorderRadius.circular(14);
    return Material(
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
        onTap: widget.onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 84,
                color: AppPalette.navyDeep,
                alignment: Alignment.center,
                child: ExcludeSemantics(
                  child: _appLink
                      ? Text(
                          'D0',
                          style: AppTextStyles.dzMonogram(theme)
                              .copyWith(fontSize: 22, color: AppPalette.white),
                        )
                      : const Icon(Icons.link, color: AppPalette.white),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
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
                      if (profile != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _profileStats(context, profile),
                          style: AppTextStyles.dzMeta(theme),
                          maxLines: 1,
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
  }

  String _profileStats(BuildContext context, identity.Profile profile) {
    final format = NumberFormat.compact(
      locale: Localizations.localeOf(context).toString(),
    );
    final posts = profile.postsCount.toInt();
    final followers = profile.followersCount.toInt();
    return '${format.format(posts)} ${posts == 1 ? 'post' : 'posts'} · '
        '${format.format(followers)} ${followers == 1 ? 'follower' : 'followers'}';
  }
}
