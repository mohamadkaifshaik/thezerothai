import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../data/beacons_repository.dart';
import '../../../domain/beacon_labels.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../beacon_icons.dart';
import '../../beacons_error_messages.dart';
import '../../bloc/beacon_detail_cubit.dart';
import '../../bloc/beacon_detail_state.dart';
import '../../bloc/plans_session.dart';
import '../detail/join_note_sheet.dart';
import '../detail/quick_join.dart';

/// The trailing label once the viewer has asked to join from this card.
const kPlanRequested = 'Requested';

/// The join action's label: joining is a request the organiser answers, so
/// it reads like the plan page's button.
const kPlanAskToJoin = 'Ask to join';

/// Whether a post's plan card is drawn: the `post_beacon_embed` flag of the
/// caller (false when no session is above, as in some tests).
bool postBeaconEmbedEnabled(BuildContext context) {
  try {
    return isFeatureEnabled(context, kFeaturePostBeaconEmbed);
  } on ProviderNotFoundException {
    return false;
  }
}

/// The plan a post shares (`Post.beacon`, F5), as the navy plan strip of the
/// designs: the activity eyebrow, the title over its start time, the status
/// when the plan is not open, and "Ask to join".
///
/// - The server decides the preview for this viewer: an `unavailable` one
///   draws nothing (the post's own card is not drawn either).
/// - With `beacons` on, the strip opens the plan page and an OPEN plan
///   offers "Ask to join" to anyone but the post's author (only an organiser
///   can share their plan, so the author is the organiser). With `beacons`
///   off it is display only: no tap, no Join.
/// - 0 RPCs to draw it. Join runs the plan page's flow through
///   [BeaconDetailCubit]: one GetBeacon for the viewer's state (a viewer who
///   cannot ask, because they already asked or joined, gets the plan page
///   instead), the join note sheet, then RequestToJoin. A failure shows the
///   plans error copy in a snackbar.
class PostBeaconEmbed extends StatefulWidget {
  const PostBeaconEmbed({
    super.key,
    required this.beacon,
    required this.authorIsViewer,
    this.preview = false,
  });

  final pb.BeaconPreview beacon;

  /// The post is the viewer's own: their own plan, so no Join.
  final bool authorIsViewer;

  /// The card as the composer shows it before the post exists: no tap to the
  /// plan page and no Join, whatever the flags.
  final bool preview;

  @override
  State<PostBeaconEmbed> createState() => _PostBeaconEmbedState();
}

class _PostBeaconEmbedState extends State<PostBeaconEmbed> {
  bool _busy = false;

  pb.BeaconPreview get _beacon => widget.beacon;

  /// The account's session (null without one, as in some tests): it keeps
  /// the plans asked for this session, so "Requested" survives the card
  /// being scrolled away and rebuilt.
  PlansSession? _session() {
    try {
      return context.read<PlansSession?>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool get _requested =>
      _session()?.requestedFromPost(_beacon.beaconId) ?? _requestedHere;

  /// Without a session: this card's own memory.
  bool _requestedHere = false;

  bool _beaconsOn(BuildContext context) {
    try {
      return isFeatureEnabled(context, kFeatureBeacons);
    } on ProviderNotFoundException {
      return false;
    }
  }

  BeaconsRepository? _repository() {
    try {
      return context.read<BeaconsRepository>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _openPlan() =>
      unawaited(context.push(AppRouter.planPath(_beacon.beaconId)));

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _join() async {
    final repository = _repository();
    if (repository == null || _busy) return;
    setState(() => _busy = true);
    final cubit = BeaconDetailCubit(
      repository: repository,
      beaconId: _beacon.beaconId,
    );
    try {
      await cubit.load();
      if (!mounted) return;
      final loaded = cubit.state;
      final view = loaded.view;
      if (loaded.status == BeaconDetailStatus.error || view == null) {
        final error = loaded.error;
        _say(
          error == null
              ? 'Something went wrong. Please try again.'
              : beaconsErrorMessage(error),
        );
        return;
      }
      if (!view.viewer.canRequest) {
        // Already asked, already going, or the plan stopped taking people
        // since this page was loaded: the plan page says which.
        _openPlan();
        return;
      }
      setState(() => _busy = false);
      // The card has no viewer state, but the GetBeacon above does: with
      // `beacon_quick_join` on and the organiser not following the viewer,
      // the note is required.
      final note = await showJoinNoteSheet(
        context,
        title: view.beacon.title,
        noteRequired:
            quickJoinEnabled(context, listen: false) &&
            !view.viewer.quickJoinAllowed,
      );
      if (note == null || !mounted) return;
      setState(() => _busy = true);
      final ok = await cubit.request(note);
      if (!mounted) return;
      if (ok) {
        _session()?.markRequestedFromPost(_beacon.beaconId);
        setState(() => _requestedHere = true);
      } else {
        _say(
          cubit.state.actionError ?? 'Something went wrong. Please try again.',
        );
      }
    } finally {
      unawaited(cubit.close());
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Nothing for a plan the viewer cannot see, and nothing for the bare
    // form the surfaces that do not hydrate plans send (search, bookmarks,
    // likes): no false "unavailable", and nothing of the plan leaks.
    if (_beacon.unavailable) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final beaconsOn = _beaconsOn(context);
    final status = _beacon.status;
    final open = status == beacons.BeaconStatus.BEACON_STATUS_OPEN;
    final canJoin =
        !widget.preview &&
        beaconsOn &&
        open &&
        !widget.authorIsViewer &&
        !_requested &&
        _repository() != null;
    final activity = activityLabel(_beacon.activity);
    final when = _beacon.hasStartAt()
        ? planEmbedWhen(_beacon.startAt.toDateTime(), DateTime.now())
        : '';
    // An unknown status (UNSPECIFIED, or a value this build lacks) draws
    // nothing and, like every status but OPEN, offers no Join.
    final statusText =
        open ||
            status == beacons.BeaconStatus.BEACON_STATUS_UNSPECIFIED ||
            !beacons.BeaconStatus.values.contains(status)
        ? null
        : statusLabel(status);
    final muted = AppPalette.mutedOnDark;
    final eyebrow = AppTextStyles.eyebrow(theme)
        .copyWith(color: AppPlanStrip.accent);

    // The strip is one node (its label, and the strip's tap with `beacons`
    // on); Join is a separate button inside it, never merged into the label.
    final label = [
      'Plan, $activity',
      if (_beacon.title.isNotEmpty) _beacon.title,
      if (when.isNotEmpty) when,
      ?statusText,
      if (_requested) kPlanRequested,
    ].join(', ');
    final summary = ExcludeSemantics(
      key: const ValueKey('post-plan-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                activityIcon(_beacon.activity),
                size: AppIconSize.sm,
                color: AppPlanStrip.accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  'Plan · $activity'.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: eyebrow,
                ),
              ),
              if (statusText != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Text(
                  statusText,
                  key: const ValueKey('post-plan-status'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: status == beacons.BeaconStatus.BEACON_STATUS_ENDED
                        ? AppPalette.dangerOnDark
                        : AppPalette.pearl,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          if (_beacon.title.isNotEmpty)
            Text(
              _beacon.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppPalette.pearl,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (when.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                when,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );

    final Widget? trailing = _requested
        ? ExcludeSemantics(
            child: Text(
              kPlanRequested,
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppPlanStrip.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        : canJoin
        ? _JoinButton(busy: _busy, onPressed: _join)
        : null;

    return Semantics(
      key: ValueKey('post-plan-${_beacon.beaconId}'),
      container: true,
      button: beaconsOn && !widget.preview,
      label: label,
      child: AppPlanStrip(
        onTap: beaconsOn && !widget.preview ? _openPlan : null,
        child: trailing == null
            ? summary
            : LayoutBuilder(
                builder: (context, constraints) {
                  // Beside the summary while it keeps at least
                  // [kPlanSummaryMinWidth]; under it otherwise (a phone at
                  // large text).
                  final beside =
                      constraints.maxWidth -
                          _trailingWidth(context, theme) -
                          AppSpacing.smd >=
                      kPlanSummaryMinWidth;
                  if (beside) {
                    return Row(
                      children: [
                        Expanded(child: summary),
                        const SizedBox(width: AppSpacing.smd),
                        trailing,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      summary,
                      const SizedBox(height: AppSpacing.sm),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: trailing,
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  /// The width the trailing Join (or "Requested") takes beside the summary,
  /// at the current text scale.
  double _trailingWidth(BuildContext context, ThemeData theme) {
    final requested = _requested;
    final painter = TextPainter(
      text: TextSpan(
        text: requested ? kPlanRequested : kPlanAskToJoin,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    if (requested) return width;
    final button = width + 2 * AppSpacing.smd + 2 * AppSize.componentBorder;
    return button < kPlanJoinMaxWidth ? button : kPlanJoinMaxWidth;
  }
}

/// The least the plan summary keeps beside Join; narrower, Join goes under
/// it.
const kPlanSummaryMinWidth = 140.0;

/// The widest Join grows before its label wraps.
const kPlanJoinMaxWidth = 140.0;

/// The plan's start on the card: `Sat, Nov 14 at 6:00 AM`, with the year
/// only when it is not [now]'s year (the Plans pages keep the full date).
String planEmbedWhen(DateTime start, DateTime now) {
  final local = start.toLocal();
  final date = local.year == now.toLocal().year
      ? DateFormat.MMMEd().format(local)
      : formatScheduledDate(local);
  return '$date at ${formatScheduledClock(local)}';
}

/// "Ask to join" on the strip: the electric accent on navy, a 48 dp target,
/// never ellipsised (it wraps at large text instead).
class _JoinButton extends StatelessWidget {
  const _JoinButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: kPlanJoinMaxWidth),
      child: TextButton(
        onPressed: busy ? null : onPressed,
        style:
            TextButton.styleFrom(
              foregroundColor: AppPlanStrip.accent,
              disabledForegroundColor: AppPalette.mutedOnDark,
              minimumSize: const Size(
                AppSpacing.minTapTarget,
                AppSpacing.minTapTarget,
              ),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.smd),
              textStyle: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              side: const BorderSide(
                color: AppPlanStrip.accent,
                width: AppSize.componentBorder,
              ),
              shape: const StadiumBorder(),
            ).copyWith(
              // Pearl overlays: the default teal-on-navy focus would barely show.
              overlayColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? AppPlanStrip.focusOverlay
                    : states.contains(WidgetState.pressed)
                    ? AppPlanStrip.pressOverlay
                    : states.contains(WidgetState.hovered)
                    ? AppPlanStrip.hoverOverlay
                    : null,
              ),
              // Keyboard focus: a 2 dp pearl ring instead of the teal one.
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(
                        color: AppPalette.pearl,
                        width: AppPlanStrip.focusRingWidth,
                      )
                    : states.contains(WidgetState.disabled)
                    ? const BorderSide(
                        color: AppPalette.mutedOnDark,
                        width: AppSize.componentBorder,
                      )
                    : const BorderSide(
                        color: AppPlanStrip.accent,
                        width: AppSize.componentBorder,
                      ),
              ),
            ),
        child: busy
            ? const SizedBox.square(
                dimension: AppIconSize.sm,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppPlanStrip.accent,
                  semanticsLabel: 'Sending request',
                ),
              )
            : const Text(kPlanAskToJoin, textAlign: TextAlign.center),
      ),
    );
  }
}
