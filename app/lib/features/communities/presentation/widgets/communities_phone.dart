import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../domain/community_search.dart';
import 'community_join_control.dart';

class CommunitiesPhoneHeader extends StatelessWidget {
  const CommunitiesPhoneHeader({
    super.key,
    required this.onBack,
    required this.onSearch,
    required this.searching,
  });

  final VoidCallback onBack;
  final VoidCallback onSearch;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colorScheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppCommunitiesPhone.headerHeight,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 10, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: DzIcon(DzIcons.back, size: 22, color: ink),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Communities',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.dzTitle(theme),
                  ),
                ),
              ),
              SizedBox.square(
                dimension: AppSpacing.minTapTarget,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: AppCommunitiesPhone.tile,
                      height: AppCommunitiesPhone.tile,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dark
                            ? theme.colorScheme.surfaceContainer
                            : AppPalette.white,
                        boxShadow: [
                          if (!dark)
                            const BoxShadow(
                              color: AppCommunitiesPhone.searchShadow,
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: searching
                          ? 'Close search'
                          : 'Search communities',
                      onPressed: onSearch,
                      icon: searching
                          ? Icon(Icons.close, size: 20, color: ink)
                          : DzIcon(DzIcons.search, size: 20, color: ink),
                    ),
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

class CommunitiesPhoneHeading extends StatelessWidget {
  const CommunitiesPhoneHeading(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: AppFontSize.small,
        height: 16 / 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
      ).copyWith(color: context.appColors.secondaryOnRaised),
    ),
  );
}

class JoinedCommunityCard extends StatelessWidget {
  const JoinedCommunityCard({
    super.key,
    required this.community,
    required this.colorIndex,
    required this.onTap,
  });

  final pb.Community community;
  final int colorIndex;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const radius = BorderRadius.all(Radius.circular(AppRadius.cardSmall));
    final members = _members(community);
    const palette = [
      AppCommunitiesPhone.tealTile,
      AppCommunitiesPhone.navyTile,
      AppCommunitiesPhone.blueTile,
      AppCommunitiesPhone.greenTile,
      AppCommunitiesPhone.amberTile,
    ];
    return SizedBox(
      width: AppCommunitiesPhone.cardWidth,
      child: Material(
        color: theme.colorScheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: AppPostDetail.rule(context)),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppCommunitiesPhone.cardHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppCommunitiesPhone.inset + 1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InitialTile(
                    name: community.name,
                    colors: palette[colorIndex % palette.length],
                    size: AppCommunitiesPhone.tile,
                  ),
                  const SizedBox(height: AppCommunitiesPhone.cardGap),
                  Text(
                    community.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _nameStyle,
                  ),
                  Text(
                    members,
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      height: 15 / 12,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0,
                      color: context.appColors.secondaryOnRaised,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CreateCommunityCard extends StatelessWidget {
  const CreateCommunityCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final border = dark
        ? AppPalette.uiBorderOnDark
        : AppPalette.uiBorderOnLight;
    const radius = BorderRadius.all(Radius.circular(AppRadius.cardSmall));
    return CustomPaint(
      foregroundPainter: _CreateBorder(border),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppCommunitiesPhone.inset + 1),
            child: Row(
              children: [
                Container(
                  width: AppCommunitiesPhone.tile,
                  height: AppCommunitiesPhone.tile,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppThread.highlight,
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppCommunitiesPhone.tileRadius),
                    ),
                  ),
                  child: const DzIcon(
                    DzIcons.plus,
                    size: 22,
                    strokeWidth: 2.2,
                    color: AppPalette.tealText,
                  ),
                ),
                const SizedBox(width: AppSpacing.smd),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Create a community', style: _nameStyle),
                      _Metadata('Name, description and rules.'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateBorder extends CustomPainter {
  const _CreateBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 1.0;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.cardSmall),
        ).deflate(stroke / 2),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    for (final metric in outline.computeMetrics()) {
      for (var distance = 0.0; distance < metric.length; distance += 9) {
        canvas.drawPath(metric.extractPath(distance, distance + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CreateBorder oldDelegate) => color != oldDelegate.color;
}

class CommunityTopicPill extends StatelessWidget {
  const CommunityTopicPill({
    super.key,
    required this.topic,
    required this.selected,
    required this.onTap,
  });

  final CommunityTopic topic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Pill(
    label: topic.label,
    selected: selected,
    filled: selected,
    onTap: onTap,
    padding: 14,
    weight: FontWeight.w600,
    topHitPadding: 4,
  );
}

/// One choice pill of the communities pages (the topic pills' look): filled
/// when [selected], a 48 dp hit area.
class CommunityChoicePill extends StatelessWidget {
  const CommunityChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final String? semanticLabel;
  final bool selected;

  /// Null: disabled.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _Pill(
    label: label,
    semanticLabel: semanticLabel,
    selected: selected,
    filled: selected,
    onTap: onTap,
    padding: 14,
    weight: FontWeight.w600,
    topHitPadding: 4,
  );
}

class ExploreCommunityRow extends StatelessWidget {
  const ExploreCommunityRow({
    super.key,
    required this.community,
    required this.topic,
    required this.joinState,
    required this.onTap,
    required this.onJoin,
  });

  final pb.Community community;
  final CommunityTopic topic;
  final CommunityJoinState joinState;
  final VoidCallback onTap;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, hint) = switch (joinState) {
      CommunityJoinState.join => ('Join', 'Join ${community.name}'),
      CommunityJoinState.request => (
        'Request',
        'Request to join ${community.name}',
      ),
      CommunityJoinState.requested => (
        'Requested',
        'Requested to join ${community.name}',
      ),
      CommunityJoinState.joined => ('Joined', 'Joined ${community.name}'),
      CommunityJoinState.banned => ('Banned', kCommunityBannedText),
    };
    final join = joinState == CommunityJoinState.banned
        ? Padding(
            padding: const EdgeInsets.only(top: 6),
            child: CommunityJoinControl(
              state: CommunityJoinState.banned,
              name: community.name,
              compact: true,
            ),
          )
        : _Pill(
            label: label,
            semanticLabel: hint,
            filled:
                joinState == CommunityJoinState.join ||
                joinState == CommunityJoinState.request,
            onTap:
                joinState == CommunityJoinState.join ||
                    joinState == CommunityJoinState.request
                ? onJoin
                : null,
            padding: 16,
            weight: FontWeight.w700,
            topHitPadding: 6,
          );
    final colors = switch (topic) {
      CommunityTopic.sports ||
      CommunityTopic.learning => AppCommunitiesPhone.greenTile,
      CommunityTopic.tech ||
      CommunityTopic.gaming => AppCommunitiesPhone.blueTile,
      CommunityTopic.food ||
      CommunityTopic.art ||
      CommunityTopic.music => AppCommunitiesPhone.amberTile,
      CommunityTopic.forYou => AppCommunitiesPhone.tealTile,
    };
    final description = community.description.trim();
    final members = _members(community);
    final metadata = topic == CommunityTopic.forYou
        ? members
        : '$members · ${topic.label}';
    Widget content({required bool inline}) => Semantics(
      label: [
        community.name,
        metadata,
        if (description.isNotEmpty) description,
      ].join(', '),
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            top: 6,
            end: inline ? AppSpacing.smd : 0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InitialTile(name: community.name, colors: colors, size: 48),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(community.name, style: _nameStyle),
                    _Metadata(metadata),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: AppFontSize.label,
                          height: 19 / 14,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0,
                          color: theme.brightness == Brightness.light
                              ? AppPalette.text2
                              : theme.colorScheme.onSurface,
                        ),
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

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                constraints.maxWidth < 300) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [content(inline: false), join],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: content(inline: true)),
                join,
              ],
            );
          },
        ),
      ),
    );
  }
}

String _members(pb.Community community) {
  final count = community.memberCount.toInt();
  return count == 1 ? '1 member' : '${formatCompactCount(count)} members';
}

const _nameStyle = TextStyle(
  fontSize: AppFontSize.body,
  height: 18 / 15,
  fontWeight: FontWeight.w700,
  letterSpacing: 0,
);

class _Metadata extends StatelessWidget {
  const _Metadata(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: context.appColors.secondaryOnRaised,
      fontSize: AppFontSize.small,
      height: 16 / 13,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
    ),
  );
}

class _InitialTile extends StatelessWidget {
  const _InitialTile({
    required this.name,
    required this.colors,
    required this.size,
  });

  final String name;
  final (Color, Color) colors;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.$1,
        borderRadius: BorderRadius.circular(AppCommunitiesPhone.tileRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            name.trim().characters.firstOrNull ?? '?',
            style: TextStyle(
              color: colors.$2,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    this.semanticLabel,
    this.selected,
    required this.filled,
    required this.onTap,
    required this.padding,
    required this.weight,
    this.topHitPadding = 0,
  });

  final String label;
  final String? semanticLabel;
  final bool? selected;
  final bool filled;
  final VoidCallback? onTap;
  final double padding;
  final FontWeight weight;
  final double topHitPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = scheme.onSurface;
    final border = selected == false
        ? (dark ? AppPalette.uiBorderOnDark : AppPalette.uiBorderOnLight)
        : ink;
    const shape = StadiumBorder();
    return Semantics(
      label: semanticLabel ?? label,
      button: onTap != null,
      selected: selected,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: Padding(
          // Keep the 36 dp pill and give it an additional 12 dp to receive
          // touches. The paint stays aligned with the top of the row.
          padding: EdgeInsets.only(
            top: topHitPadding,
            bottom: 12 - topHitPadding,
          ),
          child: Ink(
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: border)),
              color: filled ? ink : scheme.surfaceContainerLowest,
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: EdgeInsets.symmetric(horizontal: padding),
              child: Align(
                widthFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    color: filled ? scheme.surfaceContainerLowest : ink,
                    fontSize: AppFontSize.label,
                    fontWeight: weight,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
