import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../primitives/buttons/app_ink_well.dart';
import '../primitives/display/app_avatar.dart';
import 'protected_badge.dart';
import 'verified_badge.dart';

/// One person in a list: a 44 dp avatar (40 in a box), the name with its verified tick and
/// lock, a muted [detail] line (the @handle), and a [trailing] control.
///
/// The name gives way first: the tick and the lock always stay. The control
/// keeps its natural width at the user's text scale, and moves under the name
/// only when the name would be left with less than a readable width.
///
/// With [onTap] the person (not the control) opens; [semanticsLabel] makes the
/// row one spoken button. A person keeps one colour everywhere:
/// the avatar's fallback tint comes from the name, unless [avatarTint] is set
/// (a group chat, where it matches the sender's name).
class PersonRow extends StatelessWidget {
  const PersonRow({
    super.key,
    required this.name,
    this.avatarUrl = '',
    this.avatarName,
    this.detail,
    this.verified,
    this.isPrivate = false,
    this.badge,
    this.below = const [],
    this.trailing,
    this.onTap,
    this.semanticsLabel,
    this.avatarTint,
    this.nameMaxLines = 1,
    this.divider = false,
    this.padding = defaultPadding,
    this.avatarSize = AppSize.avatarRow,
  });

  /// As it stands in a box of the side column.
  static const double sideAvatar = 40;
  static const EdgeInsetsGeometry sidePadding = EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
    vertical: 7,
  );

  final String name;
  final String avatarUrl;

  /// Whose initials the avatar shows without a picture, when [name] is not a
  /// name ("You").
  final String? avatarName;

  /// The line under the name: "@handle", "@handle · Moderator".
  final String? detail;
  final VerifiedKind? verified;

  /// A hint from the server: false draws nothing and never means "public".
  final bool isPrivate;

  /// A label after the name ("Banned").
  final Widget? badge;

  /// More lines under [detail]: a bio, a note, why the person is shown.
  final List<Widget> below;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? semanticsLabel;
  final Color? avatarTint;
  final int nameMaxLines;

  /// A hairline under the row.
  final bool divider;
  final EdgeInsetsGeometry padding;

  final double avatarSize;

  /// Where the name starts, for what stands under the row.
  static const double textInset =
      AppSpacing.md + AppSize.avatarRow + AppSpacing.smd;
  static const EdgeInsetsGeometry defaultPadding = EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
    vertical: 10,
  );

  /// The name's style, which the verified tick follows.
  static TextStyle? nameStyle(ThemeData theme) =>
      AppTextStyles.dzRowTitleS(theme);

  static TextStyle? detailStyle(ThemeData theme) => theme.textTheme.bodySmall
      ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = nameStyle(theme);
    final detail = this.detail;
    final person = _AdaptiveRow(
      gap: trailing == null ? 0 : AppSpacing.sm,
      minBodyWidth: _minNameColumnWidth,
      lead: Padding(
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.smd),
        child: ExcludeSemantics(
          child: AppAvatar(
            url: avatarUrl,
            name: avatarName ?? name,
            radius: avatarSize / 2,
            fallbackTint: avatarTint,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: nameMaxLines,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                if (verified case final kind?) ...[
                  const SizedBox(width: AppSpacing.xs),
                  VerifiedBadge(kind: kind, nameStyle: style),
                ],
                if (isPrivate && box.maxWidth >= _badgeMinColumnWidth) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const ProtectedBadge(),
                ],
                if (badge case final badge?) ...[
                  const SizedBox(width: AppSpacing.xs),
                  badge,
                ],
              ],
            ),
          ),
          if (detail != null && detail.isNotEmpty)
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: detailStyle(theme),
            ),
          ...below,
        ],
      ),
      actions: trailing ?? const SizedBox.shrink(),
    );
    final row = AppInkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Padding(padding: padding, child: person),
      ),
    );
    final label = semanticsLabel;
    final Widget content = label == null
        ? row
        : Semantics(
            button: onTap != null,
            label: label,
            // A control beside the person keeps its own node.
            excludeSemantics: trailing == null,
            onTap: onTap,
            child: row,
          );
    if (!divider) return content;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [content, const Divider(height: 1)],
    );
  }
}

/// The narrowest name column (dp) that still gets the lock: the 16dp badge,
/// its 4dp gap and a little of the name.
const double _badgeMinColumnWidth = 48;

/// The narrowest name column (dp) the row accepts beside the control; under
/// it the control moves onto its own line under the name. Equal to the lock's
/// minimum so a protected name always keeps its badge while it is inline.
const double _minNameColumnWidth = _badgeMinColumnWidth;

/// avatar + name column + actions. Inline when the actions fit at their
/// natural width with at least [minBodyWidth] left for the name column;
/// otherwise the actions sit on their own line under the name column, aligned
/// to its start. Decided from measured widths, never from a text scale.
class _AdaptiveRow extends MultiChildRenderObjectWidget {
  _AdaptiveRow({
    required Widget lead,
    required Widget body,
    required Widget actions,
    required this.gap,
    required this.minBodyWidth,
  }) : super(children: [lead, body, actions]);

  final double gap;
  final double minBodyWidth;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAdaptiveRow(
    gap: gap,
    minBodyWidth: minBodyWidth,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAdaptiveRow renderObject,
  ) {
    renderObject
      ..gap = gap
      ..minBodyWidth = minBodyWidth
      ..textDirection = Directionality.of(context);
  }
}

class _RenderAdaptiveRow extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _RenderAdaptiveRow({
    required double gap,
    required double minBodyWidth,
    required TextDirection textDirection,
  }) : _gap = gap,
       _minBodyWidth = minBodyWidth,
       _textDirection = textDirection;

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  double _minBodyWidth;
  set minBodyWidth(double v) {
    if (v == _minBodyWidth) return;
    _minBodyWidth = v;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection v) {
    if (v == _textDirection) return;
    _textDirection = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! ContainerBoxParentData<RenderBox>) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  @override
  void performLayout() {
    final lead = firstChild!;
    final body = childAfter(lead)!;
    final actions = childAfter(body)!;
    final width = constraints.maxWidth;

    lead.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    actions.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final free = width - lead.size.width - _gap - actions.size.width;
    final wrapped = free < _minBodyWidth;
    final bodyWidth = wrapped ? width - lead.size.width : free;
    body.layout(
      BoxConstraints(minWidth: bodyWidth, maxWidth: bodyWidth),
      parentUsesSize: true,
    );

    final double height;
    final double leadY, bodyY, actionsY, actionsX;
    if (wrapped) {
      height = math.max(
        lead.size.height,
        body.size.height + actions.size.height,
      );
      leadY = 0;
      bodyY = 0;
      actionsY = body.size.height;
      // Aligned to the text column; a control wider than that column (the
      // outlined Following at the largest text scale) starts further left
      // rather than leave the row.
      actionsX = math.min(
        lead.size.width,
        math.max(0, width - actions.size.width),
      );
    } else {
      height = math.max(
        lead.size.height,
        math.max(body.size.height, actions.size.height),
      );
      leadY = (height - lead.size.height) / 2;
      bodyY = (height - body.size.height) / 2;
      actionsY = (height - actions.size.height) / 2;
      actionsX = width - actions.size.width;
    }
    size = constraints.constrain(Size(width, height));

    double dx(double x, double w) =>
        _textDirection == TextDirection.rtl ? width - x - w : x;
    (lead.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      dx(0, lead.size.width),
      leadY,
    );
    (body.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      dx(lead.size.width, bodyWidth),
      bodyY,
    );
    (actions.parentData! as ContainerBoxParentData<RenderBox>).offset = Offset(
      dx(actionsX, actions.size.width),
      actionsY,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
