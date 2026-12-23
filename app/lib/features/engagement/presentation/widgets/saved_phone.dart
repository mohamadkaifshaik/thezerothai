import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../saved_copy.dart';

const _buttonShadow = BoxShadow(
  color: AppShadows.navy10,
  offset: Offset(0, 1),
  blurRadius: 4,
);

const _avatarTints = [
  AppPalette.navyDeep,
  AppPalette.communityAvatarBlue,
  AppPalette.avatarGreen,
  AppPalette.communityAvatarPurple,
  AppPalette.avatarPink,
];

class SavedPhoneHeader extends StatelessWidget {
  const SavedPhoneHeader({super.key, required this.onBack, this.onClear});

  final VoidCallback onBack;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 77),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 8),
          child: Row(
            children: [
              _SavedIconButton(
                label: 'Back',
                dimension: 44,
                onPressed: onBack,
                icon: const DzIcon(DzIcons.back, size: 22),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    kSavedTitle,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontFamily: AppFonts.body,
                      fontSize: AppFontSize.pageTitle,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ),
              if (onClear != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    shape: BoxShape.circle,
                    boxShadow: const [_buttonShadow],
                  ),
                  child: _SavedIconButton(
                    label: kClearHistoryLabel,
                    dimension: 44,
                    onPressed: onClear!,
                    icon: const DzIcon(DzIcons.trash, size: 20),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SavedPhoneTabs extends StatelessWidget {
  const SavedPhoneTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      container: true,
      label: 'Saved sections',
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.light
              ? AppPalette.segmentedTrackLight
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadius.panel),
        ),
        child: Row(
          spacing: 6,
          children: [
            for (var index = 0; index < labels.length; index++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: index == selectedIndex,
                  inMutuallyExclusiveGroup: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: index == selectedIndex
                          ? colors.surfaceContainerLowest
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: index == selectedIndex
                          ? const [
                              BoxShadow(
                                color: AppShadows.navy12,
                                offset: Offset(0, 1),
                                blurRadius: 4,
                              ),
                            ]
                          : null,
                    ),
                    child: InkWell(
                      onTap: () => onChanged(index),
                      borderRadius: BorderRadius.circular(18),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Center(
                          child: Text(
                            labels[index],
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: AppFontSize.label,
                              fontWeight: FontWeight.w700,
                              color: index == selectedIndex
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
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
      ),
    );
  }
}

class SavedPhoneHint extends StatelessWidget {
  const SavedPhoneHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: AppFontSize.small,
          height: 16 / 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class SavedPhoneEmpty extends StatelessWidget {
  const SavedPhoneEmpty({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 60),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurface,
              fontFamily: AppFonts.body,
              fontSize: AppFontSize.heading,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontFamily: AppFonts.body,
              fontSize: AppFontSize.body,
            ),
          ),
        ],
      ),
    );
  }
}

class SavedPhoneRow extends StatelessWidget {
  const SavedPhoneRow({
    super.key,
    required this.view,
    required this.onOpen,
    this.openedAt,
    this.actionLabel,
    this.onRemove,
  });

  final pb.PostView view;
  final DateTime? openedAt;
  final VoidCallback onOpen;
  final String? actionLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final post = view.post;
    final visibleEmbed =
        post.hasEmbedded() &&
        !post.embedded.unavailable &&
        view.embedViewerState ==
            pb.EmbedViewerState.EMBED_VIEWER_STATE_UNSPECIFIED;
    final repost = post.kind == pb.PostKind.POST_KIND_REPOST && visibleEmbed;
    final author = repost ? post.embedded.author : post.author;
    final name = author.displayName.isEmpty
        ? author.handle
        : author.displayName;
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final created = repost
        ? (post.embedded.hasCreatedAt() ? post.embedded.createdAt : null)
        : (post.hasCreatedAt() ? post.createdAt : null);
    final now = DateTime.now();
    final opened = openedAt?.toLocal();
    final time = opened != null
        ? DateUtils.isSameDay(opened, now)
              ? 'Opened today'
              : 'Opened ${_relativeTime(opened, now)}'
        : created == null
        ? ''
        : _relativeTime(created.toDateTime(), now);
    final metadata = [
      if (author.handle.isNotEmpty) '@${author.handle}',
      if (time.isNotEmpty) time,
    ].join(' · ');
    final message = repost ? post.embedded.text : post.text;
    final preview = message.trim().isNotEmpty
        ? message
        : repost
        ? _embeddedPreview(post.embedded)
        : _postPreview(post, visibleEmbed: visibleEmbed);
    final textStyle = TextStyle(
      color: colors.onSurface,
      fontFamily: AppFonts.body,
      fontSize: AppFontSize.body,
      height: 19 / 15,
      letterSpacing: 0,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            AppAvatar(
              url: author.avatarUrl,
              name: name,
              fallbackTint:
                  _avatarTints[avatarTintIndex(
                    '$name @${author.handle}',
                    tintCount: _avatarTints.length,
                  )],
              fallbackFontSize: 14,
            ),
            Expanded(
              child: InkWell(
                onTap: onOpen,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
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
                                child: VerifiedBadge(
                                  kind: verified,
                                  nameStyle: textStyle,
                                  inTextSpan: true,
                                ),
                              ),
                            ),
                          if (metadata.isNotEmpty)
                            TextSpan(
                              text: ' $metadata',
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                        ],
                      ),
                      style: textStyle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      preview,
                      style: textStyle.copyWith(
                        height: 21 / 15,
                        letterSpacing: -0.08,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onRemove != null)
              _SavedIconButton(
                label: actionLabel!,
                dimension: 40,
                onPressed: onRemove!,
                icon: DzIcon(
                  DzIcons.save,
                  size: 19,
                  fill: 1,
                  color: theme.brightness == Brightness.light
                      ? AppPalette.tealText
                      : colors.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _relativeTime(DateTime time, DateTime now) {
    final days = now.difference(time).inDays;
    if (days >= 7 && days < 28) return '${days ~/ 7}w';
    return formatRelativeTime(time, now);
  }

  String _embeddedPreview(pb.EmbeddedPost embed) {
    if (embed.hasArticle()) return embed.article.title;
    if (embed.media.isNotEmpty) return 'View media';
    return 'View post';
  }

  String _postPreview(pb.Post post, {required bool visibleEmbed}) {
    if (post.hasArticle()) return post.article.title;
    if (post.hasBeacon() && !post.beacon.unavailable) return post.beacon.title;
    if (post.hasPoll()) return 'View poll';
    if (post.media.isNotEmpty) return 'View media';
    if (post.hasEmbedded()) {
      if (!visibleEmbed) return 'Original post unavailable';
      if (post.embedded.text.trim().isNotEmpty) return post.embedded.text;
    }
    return 'View post';
  }
}

class _SavedIconButton extends StatelessWidget {
  const _SavedIconButton({
    required this.label,
    required this.dimension,
    required this.onPressed,
    required this.icon,
  });

  final String label;
  final double dimension;
  final VoidCallback onPressed;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: dimension,
            child: Center(
              child: IconTheme(
                data: IconThemeData(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
