import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../communities/data/communities_repository.dart';
import '../../lists/domain/list_text_rules.dart' show normalizeListText;
import '../../location/domain/location_models.dart';
import '../data/beacons_repository.dart';
import '../domain/beacon_labels.dart';
import '../domain/beacon_text_rules.dart';
import '../domain/beacons_feature_flag.dart';
import '../domain/plan_preview.dart';
import 'beacons_error_messages.dart';
import 'bloc/edit_beacon_cubit.dart';
import 'bloc/plans_session.dart';
import 'create_beacon_screen.dart'
    show platformPickPlanDate, platformPickPlanTime;
import 'widgets/shared/area_label.dart';
import 'widgets/form/discard_plan_dialog.dart';
import '../../../shared/widgets/primitives/inputs/app_choice_field.dart';
import 'widgets/form/plan_form.dart';
import 'widgets/form/plan_form_fields.dart';
import 'widgets/form/plan_form_page.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// Why the form is not offered (a deep link by someone who is not the
/// organiser, or to a plan that can no longer change); null when it is.
String? planEditBlock(pb.Beacon b, {required bool canManage}) {
  if (!canManage) return kPlanEditNotOrganiser;
  return switch (b.status) {
    pb.BeaconStatus.BEACON_STATUS_CANCELLED => kPlanEditCancelled,
    pb.BeaconStatus.BEACON_STATUS_ENDED => kPlanEditEnded,
    _ => null,
  };
}

const kPlanEditNotOrganiser = 'Only the organiser can edit this plan';
const kPlanEditCancelled = 'This plan was cancelled';
const kPlanEditEnded = 'This plan has ended';

/// `/plans/:id/edit` (R34): title, details, meeting point and open spots,
/// and (F28, R12) until the plan starts its date, time, duration and cost,
/// the fields `UpdateBeacon` accepts. On a live plan the audience ("Who can
/// see it", F28b) offers only the current one and wider ones: a community
/// plan may be made public, a public plan stays public, with
/// [kPlanAudienceWidenNote]. Activity and chat are shown read-only ("Set when
/// the plan was created"); once the plan has started, so are the start and
/// the cost, with why. Save is enabled when something
/// changed, the text rules pass, a new start is 5 minutes to 30 days away
/// and open spots cover the people already going. [now], [pickDate] and
/// [pickTime] are seams for tests.
///
/// The fields and their order are [PlanForm]'s, as on New plan. Beside them,
/// or under them on a phone, the plan can be cancelled.
class EditBeaconScreen extends StatefulWidget {
  const EditBeaconScreen({
    super.key,
    required this.beaconId,
    this.now,
    this.pickDate = platformPickPlanDate,
    this.pickTime = platformPickPlanTime,
  });

  final String beaconId;
  final DateTime Function()? now;
  final BeaconPickDate pickDate;
  final BeaconPickTime pickTime;

  @override
  State<EditBeaconScreen> createState() => _EditBeaconScreenState();
}

class _EditBeaconScreenState extends State<EditBeaconScreen> {
  late final EditBeaconCubit _cubit = EditBeaconCubit(
    repository: context.read<BeaconsRepository>(),
    beaconId: widget.beaconId,
  )..load();
  final _title = TextEditingController();
  final _details = TextEditingController();
  final _venue = TextEditingController();
  int? _openSpots;

  /// F28: the start (local), duration and cost as the form has them.
  DateTime? _start;
  int? _duration;
  pb.BeaconCost? _cost;
  bool _filled = false;

  /// Whether the schedule fields are on the form, decided once when it fills
  /// (a live plan that has not started). Not re-read per build: a start that
  /// passes while the form is open must not remove the fields and drop an
  /// unsaved time change; the server's `started` error explains instead.
  bool _scheduleOpen = false;

  /// F28b: whether the audience selector is on the form (a live plan,
  /// decided once when it fills), and whether a community plan is to be
  /// made public. The audience only widens, so nothing narrower is offered.
  bool _audienceOpen = false;
  bool _makePublic = false;
  bool _discarded = false;

  /// The name of the plan's community, from the communities session cache
  /// (null until read, or when it cannot be: the audience then reads
  /// "Community").
  String? _communityName;

  /// The plan with the edits, for the card beside the form and the Preview;
  /// null until it is loaded.
  final _draft = ValueNotifier<pb.Beacon?>(null);

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _details, _venue]) {
      c.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    _title.dispose();
    _details.dispose();
    _venue.dispose();
    _cubit.close();
    super.dispose();
  }

  void _changed() => _update(() {});

  /// Every change to the form goes through here, so the preview follows it.
  void _update(VoidCallback change) {
    setState(change);
    _syncDraft();
  }

  void _syncDraft() {
    final b = _filled ? _cubit.state.view?.beacon : null;
    if (b == null) {
      _draft.value = null;
      return;
    }
    final schedule = _scheduleEditable(b);
    _draft.value = editedPlan(
      b,
      title: _title.text,
      details: _details.text,
      venue: _venue.text,
      openSpots: _openSpots ?? b.openSpots,
      startAt: schedule && _startChanged(b) ? _start : null,
      durationMinutes: schedule ? _duration : null,
      cost: schedule ? _cost : null,
      makePublic: _makePublic,
    );
  }

  void _fill(pb.Beacon b) {
    if (_filled) return;
    _filled = true;
    _scheduleOpen = _live(b) && _now().isBefore(_storedStart(b));
    _audienceOpen = _live(b);
    _title.text = b.title;
    _details.text = b.details;
    _venue.text = b.venue;
    _openSpots = b.openSpots;
    _start = _storedStart(b);
    _duration = b.durationMinutes;
    _cost = b.cost;
    if (b.communityId.isNotEmpty) _loadCommunityName(b.communityId);
  }

  Future<void> _loadCommunityName(String id) async {
    final communities = context.read<CommunitiesRepository?>();
    if (communities == null || !communities.enabled) return;
    try {
      final mine = await communities.myCommunities();
      if (!mounted) return;
      final name = mine.communities
          .where((c) => c.communityId == id)
          .map((c) => c.name)
          .firstOrNull;
      if (name != null && name.isNotEmpty) {
        setState(() => _communityName = name);
      }
    } on AppException {
      // The audience reads "Community".
    }
  }

  /// The duration chips. A stored length that is not one of them (another
  /// client set it) is shown, selected, in its place rather than leaving
  /// nothing selected.
  List<int> _durationChoices() {
    final d = _duration;
    if (d == null || kBeaconDurations.contains(d)) return kBeaconDurations;
    return ([...kBeaconDurations, d]..sort());
  }

  DateTime _now() => (widget.now ?? DateTime.now)();

  static DateTime _storedStart(pb.Beacon b) => b.startAt.toDateTime().toLocal();

  static bool _live(pb.Beacon b) =>
      b.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
      b.status == pb.BeaconStatus.BEACON_STATUS_FULL;

  /// F28: start, duration and cost change only on a live plan that has not
  /// started (the server refuses them after the stored start, "started").
  bool _scheduleEditable(pb.Beacon b) => _scheduleOpen;

  /// Whether the form's start is another minute than the stored one (the
  /// pickers set minutes; a stored start's seconds are not a change).
  bool _startChanged(pb.Beacon b) {
    final start = _start;
    if (start == null) return false;
    final stored = _storedStart(b);
    return DateTime(
          start.year,
          start.month,
          start.day,
          start.hour,
          start.minute,
        ) !=
        DateTime(
          stored.year,
          stored.month,
          stored.day,
          stored.hour,
          stored.minute,
        );
  }

  /// A new start is checked as on the create form; the stored one is not
  /// (a title edit of a plan starting in 3 minutes still saves).
  BeaconTimeIssue? _timeIssue(pb.Beacon b) =>
      _scheduleEditable(b) && _startChanged(b)
      ? beaconStartIssue(_start!, _now())
      : null;

  Future<void> _pickDate() async {
    final now = _now();
    final start = _start ?? now;
    final picked = await widget.pickDate(
      context,
      initial: start.isBefore(now) ? now : start,
      first: now,
      last: now.add(kBeaconMaxLead),
    );
    if (picked == null || !mounted) return;
    _update(() {
      _start = DateTime(
        picked.year,
        picked.month,
        picked.day,
        start.hour,
        start.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final start = _start ?? _now();
    final picked = await widget.pickTime(
      context,
      initial: TimeOfDay.fromDateTime(start),
    );
    if (picked == null || !mounted) return;
    _update(() {
      _start = DateTime(
        start.year,
        start.month,
        start.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.planPath(widget.beaconId));
    }
  }

  /// Toolbar Cancel, platform back and the back gesture. Asks first when
  /// there are unsaved edits; no exit while the save is in flight.
  Future<void> _requestExit() async {
    final state = _cubit.state;
    final b = _filled ? state.view?.beacon : null;
    if (state.busy) return;
    if (b != null && _dirty(b)) {
      final discard = await confirmDiscardPlan(
        context,
        title: 'Discard your changes?',
        body: 'Your edits to this plan will not be saved.',
      );
      if (!discard || !mounted) return;
      setState(() => _discarded = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _back();
      });
      return;
    }
    _back();
  }

  bool _dirty(pb.Beacon b) =>
      normalizeListText(_title.text) != b.title ||
      normalizeListText(_details.text) != b.details ||
      normalizeListText(_venue.text) != b.venue ||
      _openSpots != b.openSpots ||
      _makePublic ||
      _areaChanged(b) ||
      (_scheduleEditable(b) &&
          (_startChanged(b) ||
              _duration != b.durationMinutes ||
              _cost != b.cost));

  bool _valid(pb.Beacon b) =>
      beaconTitleIssue(_title.text) == null &&
      beaconDetailsIssue(_details.text) == null &&
      beaconVenueIssue(_venue.text) == null &&
      _timeIssue(b) == null &&
      (_openSpots ?? 0) >=
          b.acceptedCount.clamp(kBeaconMinSpots, kBeaconMaxSpots);

  void _save() {
    final b = _cubit.state.view!.beacon;
    final schedule = _scheduleEditable(b);
    _cubit.save(
      title: normalizeListText(_title.text),
      details: normalizeListText(_details.text),
      venue: normalizeListText(_venue.text),
      openSpots: _openSpots!,
      startAt: schedule && _startChanged(b) ? _start : null,
      durationMinutes: schedule ? _duration : null,
      cost: schedule ? _cost : null,
      makePublic: _makePublic,
      areaId: _areaTouched && areaLabelsEnabled(context, listen: false)
          ? (_pickedArea?.id ?? '')
          : null,
    );
  }

  /// The area was picked or cleared on this form.
  bool _areaTouched = false;
  AreaRef? _pickedArea;

  bool _areaChanged(pb.Beacon b) =>
      _areaTouched &&
      (_pickedArea?.id ?? '') != (b.hasArea() ? b.area.areaId : '');

  /// The area the form shows: the picked one, else the plan's own.
  String? _areaLabel(pb.Beacon? b) {
    if (_areaTouched) return _pickedArea?.label;
    if (b == null || !b.hasArea() || b.area.areaId.isEmpty) return null;
    return areaLabelText(b.area);
  }

  Future<void> _pickArea() async {
    final stored = _cubit.state.view?.beacon;
    final picked = await pickPlanArea(
      context,
      _areaTouched || stored == null ? _pickedArea : planAreaRef(stored.area),
    );
    if (picked == null || !mounted) return;
    _update(() {
      _areaTouched = true;
      _pickedArea = picked;
    });
  }

  Future<void> _cancelPlan() async {
    if (_cubit.state.busy) return;
    if (!await confirmCancelPlan(context) || !mounted) return;
    await _cubit.cancelPlan();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<EditBeaconCubit, EditBeaconState>(
    bloc: _cubit,
    listenWhen: (a, b) =>
        (a.saved != b.saved && b.saved != null) ||
        a.cancelled != b.cancelled ||
        (a.view == null && b.view != null),
    listener: (context, state) {
      // The controllers are filled here, outside build (their listeners
      // call setState).
      if (state.view != null && !_filled) {
        _update(() => _fill(state.view!.beacon));
      }
      if (state.saved != null || state.cancelled) {
        context.read<PlansSession?>()?.refreshAfterWrite();
        _back();
      }
    },
    builder: (context, state) {
      final b = _filled ? state.view?.beacon : null;
      final loaded = state.view;
      final blocked = loaded == null
          ? null
          : planEditBlock(loaded.beacon, canManage: loaded.viewer.canManage);
      if (blocked != null) return _blocked(blocked);
      final busy = state.busy;
      return PopScope(
        canPop:
            state.saved != null ||
            state.cancelled ||
            _discarded ||
            (!busy && (b == null || !_dirty(b))),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _requestExit();
        },
        child: PlanFormPage(
          title: 'Edit plan',
          onClose: _requestExit,
          actionLabel: 'Save changes',
          onAction: b != null && !busy && _dirty(b) && _valid(b) ? _save : null,
          busy: busy,
          busyLabel: 'Saving plan',
          draft: _draft,
          form: b == null ? _unready(state) : _form(context, state, b),
          onCancelPlan: _cancelPlan,
        ),
      );
    },
  );

  Widget _blocked(String title) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          AppBackHeader(title: 'Edit plan', onBack: _back),
          Expanded(
            child: Center(
              child: AppEmptyView(
                icon: DzIcons.lock,
                title: title,
                action: AppPillButton(
                  label: 'Back',
                  variant: AppButtonVariant.text,
                  onPressed: _back,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _unready(EditBeaconState state) => state.error == null
      ? const UserListSkeleton(rows: 2, semanticsLabel: 'Loading plan')
      : Center(
          child: AppEmptyView(
            icon: DzIcons.warning,
            title: beaconsErrorMessage(state.error!),
            action: AppPillButton(
              label: 'Retry',
              compact: true,
              onPressed: _cubit.load,
            ),
          ),
        );

  Widget _form(BuildContext context, EditBeaconState state, pb.Beacon b) {
    final enabled = !state.busy;
    final schedule = _scheduleEditable(b);
    final community = b.communityId.isNotEmpty;
    return PlanForm(
      enabled: enabled,
      title: _title,
      venue: _venue,
      details: _details,
      when: schedule
          ? PlanFormWhen(
              start: _start!,
              minutes: _duration!,
              lengths: _durationChoices(),
              onPickDate: _pickDate,
              onPickTime: _pickTime,
              onLength: (m) => _update(() => _duration = m),
              error: beaconTimeError(_timeIssue(b)),
            )
          : null,
      area: areaLabelsEnabled(context)
          ? PlanAreaField(
              label: _areaLabel(b),
              enabled: enabled,
              onPick: _pickArea,
              onClear: () => _update(() {
                _areaTouched = true;
                _pickedArea = null;
              }),
            )
          : null,
      spots: _openSpots ?? b.openSpots,
      minSpots: b.acceptedCount.clamp(kBeaconMinSpots, kBeaconMaxSpots),
      onSpots: (n) => _update(() => _openSpots = n),
      going: b.acceptedCount,
      host: b.organiser,
      choices: [
        // F28b: only the plan's audience and wider ones.
        if (_audienceOpen)
          ({required row}) => AppChoiceField<bool>(
            label: 'Who can see it',
            icon: DzIcons.eye,
            values: community ? const [false, true] : const [true],
            selected: !community || _makePublic,
            text: (public) =>
                public ? 'Everyone' : (_communityName ?? 'Community'),
            enabled: enabled,
            onSelected: (public) =>
                _update(() => _makePublic = community && public),
            row: row,
            note: kPlanAudienceWidenNote,
          ),
        if (schedule)
          ({required row}) => AppChoiceField<pb.BeaconCost>(
            label: 'Cost',
            icon: DzIcons.card,
            values: kPlanCosts,
            selected: _cost!,
            text: costLabel,
            enabled: enabled,
            onSelected: (c) => _update(() => _cost = c),
            row: row,
          ),
      ],
      lead: [
        if (schedule && b.acceptedCount > 0)
          AppNote(planEditNotice(b.acceptedCount)),
      ],
      preview: () => unawaited(showPlanPreview(context, _draft)),
      moreTrail: _ReadOnly(
        beacon: b,
        started: !schedule,
        showAudience: !_audienceOpen,
        communityName: _communityName,
      ),
      trail: [if (state.saveError case final error?) PlanFormError(error)],
    );
  }
}

/// What the form does not change, shown as it is (the designs' "Set when
/// the plan was created"): the activity and chat, and the audience when the
/// form has no audience selector ([showAudience]: a plan that is no longer
/// live). Once the plan has started ([started]), the start and the cost
/// too, with why.
class _ReadOnly extends StatelessWidget {
  const _ReadOnly({
    required this.beacon,
    required this.started,
    required this.showAudience,
    required this.communityName,
  });

  final String? communityName;
  final pb.Beacon beacon;
  final bool started;
  final bool showAudience;

  @override
  Widget build(BuildContext context) {
    final b = beacon;
    final audience = b.communityId.isEmpty
        ? 'Public'
        : (communityName ?? 'Community');
    return PlanReadOnlyBox(
      title: started ? kPlanFixedNow : kPlanSetAtCreation,
      lines: [
        if (started) ...[
          'Starts ${beaconWhenText(b)}',
          'Cost: ${costLabel(b.cost)}',
        ],
        '${activityLabel(b.activity)} · Chat: '
            '${chatPreferenceLabel(b.chatPreference)}',
        if (showAudience) 'Who can see it: $audience',
      ],
      note: started ? kPlanStartedNote : null,
    );
  }
}
