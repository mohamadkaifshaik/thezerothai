part of 'post_card.dart';

/// The display name, then the verified and protected badges. In a row
/// aligned on the text baseline ([onBaseline]) the badges sit on the middle
/// of the name's line, as in the rows aligned on their centres.
List<Widget> _nameWithBadges(
  ThemeData theme, {
  required String displayName,
  required VerifiedKind? verified,
  required bool protected,
  TextStyle? style,
  bool onBaseline = false,
}) {
  final nameStyle = style ?? theme.textTheme.titleSmall;
  Widget badge(Widget glyph) =>
      onBaseline ? CentredOnTextLine(style: nameStyle, child: glyph) : glyph;
  return [
    Flexible(
      child: Text(
        displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: nameStyle,
      ),
    ),
    if (verified != null) ...[
      const SizedBox(width: AppSpacing.xs),
      badge(VerifiedBadge(kind: verified, nameStyle: nameStyle)),
    ],
    if (protected) ...[
      const SizedBox(width: AppSpacing.xs),
      badge(const ProtectedBadge()),
    ],
  ];
}

/// The opened post's author: the name (and badges) over the handle, with no
/// relative time (the full time sits under the post).
class _FocalAuthorLines extends StatelessWidget {
  const _FocalAuthorLines({
    required this.displayName,
    required this.handle,
    required this.verified,
    required this.protected,
  });

  final String displayName;
  final String? handle;
  final VerifiedKind? verified;
  final bool protected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: _nameWithBadges(
            theme,
            displayName: displayName,
            verified: verified,
            protected: protected,
            // The PostDetail designs' 16 sp name.
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: AppFontSize.row,
            ),
          ),
        ),
        if (handle != null)
          Text(
            '@$handle',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.dzSubtitle(theme),
          ),
      ],
    );
  }
}

class _AuthorLine extends StatelessWidget {
  const _AuthorLine({
    required this.displayName,
    required this.handle,
    required this.verified,
    required this.time,
    required this.homeReferenceStyle,
    this.replyReferenceStyle = false,
    this.threadReferenceStyle = false,
    this.threadAuthor = false,
    this.threadReply = false,
    this.protected = false,
  });

  /// A reply in the phone thread (screen 41): the "Author" tag in the
  /// design's teal pair.
  final bool threadReply;

  final String displayName;
  final String? handle;
  final VerifiedKind? verified;
  final bool protected;
  final String time;
  final bool homeReferenceStyle;
  final bool replyReferenceStyle;
  final bool threadReferenceStyle;
  final bool threadAuthor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final lightThread =
        threadReferenceStyle && theme.brightness == Brightness.light;
    final threadStyle = AppTextStyles.dzBody(theme).copyWith(
      height: 19 / 15,
      letterSpacing: 0,
      color: lightThread ? AppPostDetail.inkLight : null,
    );
    final metaStyle = threadReferenceStyle
        ? threadStyle.copyWith(
            color: lightThread ? AppPostDetail.mutedLight : muted,
          )
        : homeReferenceStyle || replyReferenceStyle
        ? AppTextStyles.dzBody(theme).copyWith(color: muted)
        : theme.textTheme.bodyMedium?.copyWith(color: muted);
    return FairRow(
      crossAxisAlignment: homeReferenceStyle || replyReferenceStyle
          ? CrossAxisAlignment.baseline
          : CrossAxisAlignment.center,
      textBaseline: TextBaseline.alphabetic,
      children: [
        ..._nameWithBadges(
          theme,
          displayName: displayName,
          verified: verified,
          protected: protected,
          onBaseline: homeReferenceStyle || replyReferenceStyle,
          style: threadReferenceStyle
              ? threadStyle.copyWith(fontWeight: FontWeight.w700)
              : replyReferenceStyle
              ? AppTextStyles.dzBody(theme)
                    .copyWith(fontWeight: FontWeight.w700)
              : null,
        ),
        if (threadAuthor)
          Container(
            margin: const EdgeInsetsDirectional.only(start: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.light
                  ? (threadReply
                        ? AppThread.authorFill
                        : AppPostDetail.authorFillLight)
                  : theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(threadReply ? 5 : 4),
            ),
            child: Text(
              'Author',
              style: AppTextStyles.dzMeta(theme).copyWith(
                fontSize: AppFontSize.badge,
                fontWeight: threadReply ? FontWeight.w800 : FontWeight.w700,
                color: theme.brightness == Brightness.light
                    ? (threadReply
                          ? AppPalette.tealText
                          : AppPostDetail.authorInkLight)
                    : theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        if ((replyReferenceStyle || threadReferenceStyle) &&
            (handle != null || time.isNotEmpty)) ...[
          SizedBox(width: threadReferenceStyle ? 6 : AppSpacing.xs),
          Flexible(
            child: Text(
              [
                if (handle != null) '@$handle',
                if (time.isNotEmpty) time,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ] else if (handle != null) ...[
          SizedBox(width: homeReferenceStyle ? 6 : AppSpacing.xs),
          Flexible(
            child: Text(
              '@$handle',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ],
        if (!replyReferenceStyle &&
            !threadReferenceStyle &&
            time.isNotEmpty) ...[
          Text(' · ', style: metaStyle),
          Text(time, maxLines: 1, style: metaStyle),
        ],
      ],
    );
  }
}
