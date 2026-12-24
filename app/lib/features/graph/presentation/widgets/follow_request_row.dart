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

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.item,
    required this.line,
    required this.answer,
    required this.onAccept,
    required this.onDecline,
    required this.onFollowBack,
  });

  final graph.UserListItem item;

  /// What the viewer shares with them, in place of the bio.
  final String? line;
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
    final about = line ?? item.bio.trim();
    return PersonRow(
      name: name,
      avatarUrl: user.avatarUrl,
      detail: gone ? null : '@${user.handle}',
      below: [
        if (!gone && about.isNotEmpty)
          Text(
            about,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
      onTap: gone
          ? null
          : () => context.push(AppRouter.profileByIdPath(user.userId)),
      verified: verified,
      isPrivate: user.isPrivate && !gone,
      trailing: gone ? null : _actions(context),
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
          child: Text(
            'Declined',
            style: _requestText(
              13,
              colors.onSurfaceVariant,
              weight: FontWeight.w600,
            ),
          ),
        );
      }
      final label = switch (state) {
        graph.FollowState.FOLLOW_STATE_FOLLOWING => 'Following',
        graph.FollowState.FOLLOW_STATE_REQUESTED => 'Requested',
        _ => 'Follow back',
      };
      return AppPillButton(
        label: label,
        semanticsLabel: '$label $handle',
        compact: true,
        variant: _hasFollow(state)
            ? AppButtonVariant.outline
            : AppButtonVariant.navy,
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
        AppPillButton(
          label: 'Accept',
          semanticsLabel: 'Accept follow request from $handle',
          compact: true,
          variant: AppButtonVariant.navy,
          onPressed: answer == null ? onAccept : null,
        ),
      ],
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
