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

/// A list card's or conversation row's author on one line: the name (and
/// badges), the handle and the age.
class _AuthorLine extends StatelessWidget {
  const _AuthorLine({
    required this.displayName,
    required this.handle,
    required this.verified,
    required this.time,
    this.protected = false,
    this.nameFirst = false,
  });

  /// A row of a conversation, where the line is short: the name stays whole
  /// and the handle gives way. In a list the two share what there is.
  final bool nameFirst;

  final String displayName;
  final String? handle;
  final VerifiedKind? verified;
  final bool protected;
  final String time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metaStyle = AppTextStyles.dzBody(theme)
        .copyWith(color: theme.colorScheme.onSurfaceVariant);
    // Large text has no room for both: the photo and the name say who it is.
    final handle = MediaQuery.textScalerOf(context).scale(1) >= 1.5
        ? null
        : this.handle;
    return FairRow(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      keep: {
        if (time.isNotEmpty) (handle == null ? 1 : 2): .5,
        if (nameFirst) 0: 1,
      },
      children: [
        ..._nameWithBadges(
          theme,
          displayName: displayName,
          verified: verified,
          protected: protected,
          onBaseline: true,
        ),
        if (handle != null) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '@$handle',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ],
        if (time.isNotEmpty) ...[
          Text(' · ', style: metaStyle),
          Flexible(
            child: Text(
              time,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metaStyle,
            ),
          ),
        ],
      ],
    );
  }
}
