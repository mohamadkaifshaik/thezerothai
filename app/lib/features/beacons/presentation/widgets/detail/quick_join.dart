import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../data/beacons_repository.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../bloc/beacon_detail_cubit.dart';
import '../../bloc/plans_session.dart';
import 'join_note_sheet.dart';

/// The label of the one-tap join.
const kPlanImIn = "I'm in";

/// Whether one-tap join is on for the caller: `beacons` and
/// `beacon_quick_join` both listed (false when no session is above, as in
/// some tests).
///
/// [listen] false is for event handlers (a non-reactive read).
bool quickJoinEnabled(BuildContext context, {bool listen = true}) {
  final read = listen ? isFeatureEnabled : featureEnabledSnapshot;
  try {
    return read(context, kFeatureBeacons) &&
        read(context, kFeatureBeaconQuickJoin);
  } on ProviderNotFoundException {
    return false;
  }
}

/// Whether [viewer] gets "I'm in": the flag is on and the server said so.
bool showsQuickJoin(BuildContext context, pb.ViewerState viewer) =>
    viewer.quickJoinAllowed && quickJoinEnabled(context);

/// One tap: RequestToJoin with an empty note through [cubit] (same key,
/// pending state and error copy as the sheet path). When the server answers
/// `note_required` (the organiser's follow was undone since the list was
/// read), opens the note sheet for [title] with the note required, and sends
/// from there. True when a request went through; false when refused or the
/// sheet was dismissed ([BeaconDetailState.actionError] has the copy).
Future<bool> quickJoin(
  BuildContext context,
  BeaconDetailCubit cubit, {
  required String title,
  ValueChanged<bool>? onBusy,
}) async {
  if (await cubit.request('')) return true;
  if (!cubit.state.noteRequired || !context.mounted) return false;
  // Not busy while the sheet is open; busy again while its note is sent.
  onBusy?.call(false);
  final note = await showJoinNoteSheet(
    context,
    title: title,
    noteRequired: true,
  );
  if (note == null || !context.mounted) return false;
  onBusy?.call(true);
  return cubit.request(note);
}

/// "I'm in" on a plan card: a compact pill under the card's text. Owns one
/// [BeaconDetailCubit] seeded with the card's view, so a retry after a
/// failure reuses the idempotency key. Once sent, the card says "Requested".
class PlanQuickJoinPill extends StatefulWidget {
  const PlanQuickJoinPill({super.key, required this.view, this.onJoined});

  final pb.BeaconView view;
  final VoidCallback? onJoined;

  @override
  State<PlanQuickJoinPill> createState() => _PlanQuickJoinPillState();
}

class _PlanQuickJoinPillState extends State<PlanQuickJoinPill> {
  BeaconDetailCubit? _cubit;
  bool _busy = false;
  bool _requested = false;

  @override
  void dispose() {
    unawaited(_cubit?.close());
    super.dispose();
  }

  Future<void> _tap() async {
    if (_busy) return;
    final repository = context.read<BeaconsRepository>();
    final cubit = _cubit ??= BeaconDetailCubit(
      repository: repository,
      beaconId: widget.view.beacon.beaconId,
      initialView: widget.view,
    );
    final messenger = ScaffoldMessenger.of(context);
    PlansSession? session;
    try {
      session = context.read<PlansSession?>();
    } on ProviderNotFoundException {
      session = null;
    }
    setState(() => _busy = true);
    final title = widget.view.beacon.title;
    final bool ok;
    final quickEnabled = quickJoinEnabled(context, listen: false);
    if (widget.onJoined == null ||
        (quickEnabled && widget.view.viewer.quickJoinAllowed)) {
      ok = await quickJoin(
        context,
        cubit,
        title: title,
        // Keep the list control disabled while its fallback sheet is open.
        onBusy: widget.onJoined != null
            ? null
            : (busy) {
                if (mounted) setState(() => _busy = busy);
              },
      );
    } else {
      final note = await showJoinNoteSheet(
        context,
        title: title,
        noteRequired: quickEnabled,
      );
      if (!mounted) return;
      if (note == null) {
        setState(() => _busy = false);
        return;
      }
      ok = await cubit.request(note);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _requested = ok;
    });
    if (ok) {
      final onJoined = widget.onJoined;
      if (onJoined != null) {
        onJoined();
      } else {
        session?.refreshAfterWrite();
      }
    } else if (cubit.state.actionError case final message?) {
      messenger.showAppSnack(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onJoined != null) {
      return PlansPhoneButton(
        label: _requested ? 'Requested' : 'Join',
        outline: _requested,
        busy: _busy,
        onPressed: _busy || _requested ? null : _tap,
      );
    }
    if (_requested) {
      final theme = Theme.of(context);
      return Text(
        'Requested',
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      );
    }
    return AppPillButton(
      label: kPlanImIn,
      compact: true,
      busy: _busy,
      busySemanticsLabel: 'Sending request',
      onPressed: _busy ? null : _tap,
    );
  }
}

/// The 38 dp card action and 46 dp empty-state action in screen 7.
class PlansPhoneButton extends StatelessWidget {
  const PlansPhoneButton({
    super.key,
    required this.label,
    this.onPressed,
    this.outline = false,
    this.busy = false,
    this.large = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool outline;
  final bool busy;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final ink = outline ? colors.strongPillFill : colors.strongPillLabel;
    final shape = StadiumBorder(
      side: BorderSide(color: colors.strongPillFill, width: 1.5),
    );
    return AppTapArea(
      child: Semantics(
        button: onPressed != null || busy,
        enabled: busy ? false : null,
        liveRegion: busy,
        label: busy ? 'Sending request' : label,
        onTap: onPressed,
        excludeSemantics: true,
        child: Material(
          color: outline
              ? theme.colorScheme.surfaceContainerLowest
              : colors.strongPillFill,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onPressed,
            child: Container(
              constraints: BoxConstraints(minHeight: large ? 46 : 38),
              padding: EdgeInsets.symmetric(
                horizontal: large ? 22 : 19.5,
                vertical: 4,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: ink,
                    fontSize: large ? 15 : 14,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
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
