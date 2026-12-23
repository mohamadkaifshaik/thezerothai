part of '../follow_requests_screen.dart';

TextStyle _requestText(
  double size,
  Color color, {
  FontWeight weight = FontWeight.w400,
  double? height,
}) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
);

class _PhoneHeader extends StatelessWidget {
  const _PhoneHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 6, end: 12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: onBack,
                  icon: Transform.flip(
                    flipX: Directionality.of(context) == TextDirection.rtl,
                    child: _RequestGlyph.back.draw(22, ink),
                  ),
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Follow requests',
                      style: _requestText(
                        22,
                        ink,
                        weight: FontWeight.w800,
                      ).copyWith(letterSpacing: -0.4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: AppPostDetail.rule(context)),
      ],
    );
  }
}

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.smd + 2,
        AppSpacing.md,
        AppSpacing.actionGap,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.smd + 2,
        vertical: AppSpacing.smd,
      ),
      decoration: BoxDecoration(
        color: light ? AppFollowRequests.noticeLight : colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RequestGlyph.lock.draw(
            18,
            light ? AppPalette.tealText : colors.onPrimaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your posts are protected. Only people you accept can see them.',
              style: _requestText(
                13,
                light
                    ? AppFollowRequests.noticeInkLight
                    : colors.onPrimaryContainer,
                height: 19 / 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneRequestRow extends StatelessWidget {
  const _PhoneRequestRow({
    super.key,
    required this.item,
    required this.answer,
    required this.onAccept,
    required this.onDecline,
    required this.onFollowBack,
  });

  final graph.UserListItem item;
  final _Answer? answer;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback? onFollowBack;

  @override
  Widget build(BuildContext context) {
    final user = applyUserSummaryOverlay(
      item.user,
      watchUserSummary(context, item.user.userId),
    );
    final gone = isUnavailableUserId(user.userId);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = gone
        ? kUnavailableAccountName
        : user.displayName.isEmpty
        ? '@${user.handle}'
        : user.displayName;
    final verified = gone
        ? null
        : verifiedKindOf(
            brand: user.verified,
            subscriber: user.subscriptionVerified,
          );
    final bio = item.bio.trim();
    final subtitle = bio.isEmpty ? '@${user.handle}' : '@${user.handle} · $bio';
    final avatar = AppAvatar(
      url: user.avatarUrl,
      name: name,
      radius: 24,
      fallbackFontSize: 16,
      fallbackTint:
          AppFollowRequests.avatarTints[avatarTintIndex(
            name,
            tintCount: AppFollowRequests.avatarTints.length,
          )],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _requestText(
                  15,
                  colors.onSurface,
                  weight: FontWeight.w700,
                  height: 18 / 15,
                ),
              ),
            ),
            // The name gives way first; the tick and the lock stay.
            if (verified != null) ...[
              const SizedBox(width: 4),
              VerifiedBadge(
                kind: verified,
                nameStyle: _requestText(
                  15,
                  colors.onSurface,
                  weight: FontWeight.w700,
                  height: 18 / 15,
                ),
              ),
            ],
            if (user.isPrivate && !gone) ...[
              const SizedBox(width: 4),
              const ProtectedBadge(),
            ],
          ],
        ),
        if (!gone)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _requestText(13, colors.onSurfaceVariant, height: 16 / 13),
          ),
      ],
    );
    final actions = gone ? null : _actions(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.smd,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Give the name room on narrow screens with large text.
              final stack =
                  actions != null &&
                  constraints.maxWidth <
                      185 + MediaQuery.textScalerOf(context).scale(14) * 8;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      avatar,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Transform.translate(
                          offset: stack ? Offset.zero : const Offset(0, 1),
                          child: details,
                        ),
                      ),
                      if (actions != null && !stack) ...[
                        const SizedBox(width: 10),
                        actions,
                      ],
                    ],
                  ),
                  if (stack) actions,
                ],
              );
            },
          ),
        ),
        Divider(height: 1, color: AppPostDetail.rule(context)),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final handle = '@${item.user.handle}';
    final answer = this.answer;
    final state = answer?.followState;
    if (state != null) {
      if (!answer!.accepted) {
        return Semantics(
          liveRegion: true,
          child: Transform.translate(
            offset: const Offset(0, 1),
            child: Text(
              'Declined',
              style: _requestText(
                13,
                colors.onSurfaceVariant,
                weight: FontWeight.w600,
              ),
            ),
          ),
        );
      }
      final label = switch (state) {
        graph.FollowState.FOLLOW_STATE_FOLLOWING => 'Following',
        graph.FollowState.FOLLOW_STATE_REQUESTED => 'Requested',
        _ => 'Follow back',
      };
      return _RequestPill(
        label: label,
        semanticLabel: '$label $handle',
        filled: !_hasFollow(state),
        resolved: true,
        onPressed: onFollowBack,
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _RequestTarget(
          label: 'Decline follow request from $handle',
          onPressed: answer == null ? onDecline : null,
          child: SizedBox.square(
            dimension: 44,
            child: Ink(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: light
                      ? AppFollowRequests.declineBorderLight
                      : colors.outline,
                ),
              ),
              child: Center(
                child: _RequestGlyph.close.draw(16, colors.onSurface),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        _RequestPill(
          label: 'Accept',
          semanticLabel: 'Accept follow request from $handle',
          onPressed: answer == null ? onAccept : null,
        ),
      ],
    );
  }
}

class _RequestPill extends StatelessWidget {
  const _RequestPill({
    required this.label,
    required this.semanticLabel,
    required this.onPressed,
    this.filled = true,
    this.resolved = false,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool filled;
  final bool resolved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final ink = colors.onSurface;
    final fill = light ? AppPalette.white : colors.surface;
    return _RequestTarget(
      label: semanticLabel,
      onPressed: onPressed,
      child: Ink(
        padding: EdgeInsets.symmetric(
          horizontal: resolved ? 17 : 16,
          vertical: 4,
        ),
        decoration: ShapeDecoration(
          color: filled ? ink : fill,
          shape: StadiumBorder(
            side: filled ? BorderSide.none : BorderSide(color: ink),
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: resolved ? 32 : 36),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Transform.translate(
              offset: const Offset(0, 1),
              child: Text(
                label,
                style: _requestText(
                  14,
                  filled ? fill : ink,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestTarget extends StatelessWidget {
  const _RequestTarget({
    required this.label,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Opacity(
        opacity: onPressed == null ? 0.6 : 1,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(widthFactor: 1, heightFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

enum _RequestGlyph {
  back,
  lock,
  close;

  Widget draw(double size, Color color) => CustomPaint(
    size: Size.square(size),
    painter: _RequestGlyphPainter(this, color),
  );
}

class _RequestGlyphPainter extends CustomPainter {
  const _RequestGlyphPainter(this.glyph, this.color);

  final _RequestGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path();
    switch (glyph) {
      case _RequestGlyph.back:
        path
          ..moveTo(15, 6)
          ..lineTo(9, 12)
          ..lineTo(15, 18);
      case _RequestGlyph.lock:
        path
          ..addRect(const Rect.fromLTRB(5, 11, 19, 21))
          ..moveTo(8, 11)
          ..lineTo(8, 7)
          ..arcToPoint(const Offset(16, 7), radius: const Radius.circular(4))
          ..lineTo(16, 11);
      case _RequestGlyph.close:
        path
          ..moveTo(6, 6)
          ..lineTo(18, 18)
          ..moveTo(18, 6)
          ..lineTo(6, 18);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = glyph == _RequestGlyph.close ? 2.6 : 2
        ..strokeCap = glyph == _RequestGlyph.lock
            ? StrokeCap.butt
            : StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RequestGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}
