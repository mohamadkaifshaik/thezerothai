import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell_bottom_inset_sliver.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../shared/widgets/primitives/app_dialog.dart';
import '../../../shared/widgets/primitives/app_form_header.dart';
import '../../../shared/widgets/primitives/app_labeled_field.dart';
import '../../../shared/widgets/primitives/app_main_column.dart';
import '../../../shared/widgets/primitives/app_pickers.dart';
import '../../communities/data/communities_repository.dart';
import '../../lists/domain/list_text_rules.dart' show normalizeListText;
import '../../location/data/location_repository.dart';
import '../../location/domain/location_models.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/beacons_repository.dart';
import '../domain/beacon_labels.dart';
import '../domain/beacon_text_rules.dart';
import '../domain/beacons_feature_flag.dart';
import '../domain/plan_preview.dart';
import '../domain/plan_quick_start.dart';
import '../domain/plan_title_suggestions.dart';
import 'beacon_icons.dart';
import 'bloc/beacons_state.dart' show BeaconsAudience;
import 'bloc/create_beacon_cubit.dart';
import 'widgets/area_label.dart';
import 'widgets/discard_plan_dialog.dart';
import 'widgets/plan_form_fields.dart';
import 'widgets/plan_more_options.dart';
import 'widgets/plan_preview.dart';
import 'widgets/plan_tips.dart';
import '../../../shared/format/scheduled_time.dart';

export 'widgets/plan_form_fields.dart' show BeaconPickDate, BeaconPickTime;

/// The date picker the plan forms open by default (the [BeaconPickDate]
/// seam): the Material one, on the content area on the tablet layout.
Future<DateTime?> platformPickPlanDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) => _platformPickDate(context, initial: initial, first: first, last: last);

/// The time picker the plan forms open by default (the [BeaconPickTime]
/// seam).
Future<TimeOfDay?> platformPickPlanTime(
  BuildContext context, {
  required TimeOfDay initial,
}) => _platformPickTime(context, initial: initial);

Future<DateTime?> _platformPickDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) => showAppDatePicker(
  context: context,
  initialDate: initial,
  firstDate: first,
  lastDate: last,
  helpText: 'Date',
);

Future<TimeOfDay?> _platformPickTime(
  BuildContext context, {
  required TimeOfDay initial,
}) =>
    showAppTimePicker(context: context, initialTime: initial, helpText: 'Time');

/// `/plans/new` (R31): the fields of section 3 with the server's rules checked
/// before sending; one CreateBeacon per submit. [now], [pickDate] and
/// [pickTime] are seams for tests.
///
/// At every width the header has a Preview action that opens the plan page's
/// own `PlanSummary` of what the form would create in a dialog, and the tips
/// ("Tips for a good plan") sit inline at the top of the form, collapsed. Cost
/// and Open spots share a row where the column has room for both. The date and
/// time pickers are dialogs on the content area on the tablet layout.
class CreateBeaconScreen extends StatefulWidget {
  const CreateBeaconScreen({
    super.key,
    this.now,
    this.pickDate = _platformPickDate,
    this.pickTime = _platformPickTime,
    this.memory,
  });

  final DateTime Function()? now;
  final BeaconPickDate pickDate;
  final BeaconPickTime pickTime;

  /// The last plan's optional choices (defaults to this session's).
  final PlanFormMemory? memory;

  @override
  State<CreateBeaconScreen> createState() => _CreateBeaconScreenState();
}

class _CreateBeaconScreenState extends State<CreateBeaconScreen> {
  late final CreateBeaconCubit _cubit = CreateBeaconCubit(
    repository: context.read<BeaconsRepository>(),
  );
  final _title = TextEditingController();
  final _details = TextEditingController();
  final _venue = TextEditingController();
  var _activity = pb.BeaconActivity.BEACON_ACTIVITY_COFFEE;
  late DateTime _startAt;
  late final DateTime _initialStart;
  var _discarded = false;
  late final PlanFormMemory _memory = widget.memory ?? PlanFormMemory.session;
  late int _durationMinutes = _memory.durationMinutes;
  late int _openSpots = _memory.openSpots;
  late pb.BeaconCost _cost = _memory.cost;
  late pb.ChatPreference _chat = _memory.chat;
  late int _initialDuration = _memory.durationMinutes;
  late int _initialSpots = _memory.openSpots;
  late pb.BeaconCost _initialCost = _memory.cost;
  late pb.ChatPreference _initialChat = _memory.chat;
  var _audiences = const [BeaconsAudience.public()];
  var _audience = const BeaconsAudience.public();
  var _initialAudience = const BeaconsAudience.public();

  /// The optional area of the meeting point (`location` on).
  AreaRef? _area;

  /// The caller's saved area, offered as "Use my area" (null: not offered).
  AreaRef? _myArea;

  /// The plan as typed, for the Preview dialog.
  late final ValueNotifier<pb.Beacon> _draft;

  /// The inline tips, open or closed.
  var _tipsOpen = false;

  /// "More options", open or closed.
  bool? _moreOpen;

  /// The quick "when" choice; null while the start is the default.
  PlanQuickStart? _quick;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _startAt = _initialStart = _defaultStart(_now());
    _draft = ValueNotifier(_draftPlan());
    _title.addListener(_changed);
    _details.addListener(_changed);
    _venue.addListener(_changed);
    unawaited(_loadMemoryThenAudiences());
    unawaited(_loadMyArea());
  }

  /// The saved choices (a restart), then the audiences that may match one.
  Future<void> _loadMemoryThenAudiences() async {
    await _memory.ensureLoaded();
    if (!mounted) return;
    _applyLoadedMemory();
    await _loadAudiences();
  }

  /// Applies the loaded choices to the fields the user has not touched yet,
  /// moving their "initial" with them so Discard stays quiet.
  void _applyLoadedMemory() {
    setState(() {
      if (_durationMinutes == _initialDuration) {
        _durationMinutes = _initialDuration = _memory.durationMinutes;
      }
      if (_openSpots == _initialSpots) {
        _openSpots = _initialSpots = _memory.openSpots;
      }
      if (_cost == _initialCost) _cost = _initialCost = _memory.cost;
      if (_chat == _initialChat) _chat = _initialChat = _memory.chat;
    });
    _draft.value = _draftPlan();
  }

  /// The caller's saved area, when it can be used here: `location` on, a
  /// valid consent and an area. Any failure or a slow answer shows nothing.
  Future<void> _loadMyArea() async {
    final repository = context.read<LocationRepository?>();
    if (repository == null || !repository.enabled) return;
    try {
      final data = await repository.getSettings().timeout(
        const Duration(seconds: 5),
      );
      if (!mounted || !data.consentValid || data.area == null) return;
      setState(() => _myArea = data.area);
    } on AppException {
      // No shortcut; the picker stays.
    } on TimeoutException {
      // Same.
    }
  }

  /// "Use my area": the area the caller already saved in Location settings
  /// (the same coarse area the picker stores: an id, never coordinates).
  void _useMyArea() {
    final mine = _myArea;
    if (mine == null) return;
    setState(() => _area = mine);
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

  /// One hour from now, rounded up to the next quarter hour.
  static DateTime _defaultStart(DateTime now) {
    final base = now.add(const Duration(hours: 1));
    final minutes = ((base.minute + 14) ~/ 15) * 15;
    return DateTime(base.year, base.month, base.day, base.hour, minutes);
  }

  Future<void> _loadAudiences() async {
    final communities = context.read<CommunitiesRepository?>();
    if (communities == null || !communities.enabled) return;
    try {
      final mine = await communities.myCommunities();
      if (!mounted) return;
      setState(() {
        _audiences = [
          const BeaconsAudience.public(),
          for (final c in mine.communities)
            BeaconsAudience.community(c.communityId, c.name),
        ];
        // The last plan's audience, when it is still one of mine.
        for (final a in _audiences) {
          if (!a.isPublic && a.id == _memory.communityId) {
            _audience = _initialAudience = a;
          }
        }
      });
    } on AppException {
      // Public stays the only audience.
    }
  }

  void _changed() => _update(() {});

  /// Every change to the form goes through here, so the preview follows it.
  void _update(VoidCallback change) {
    setState(change);
    _draft.value = _draftPlan();
  }

  /// The plan the form would create, with the caller as its organiser when
  /// the profile is loaded (nothing is fetched).
  pb.Beacon _draftPlan() {
    final profile = context.read<OnboardingBloc?>()?.state.profile;
    final handle = profile?.handle ?? '';
    return draftPlan(
      activity: _activity,
      title: _title.text,
      details: _details.text,
      venue: _venue.text,
      startAt: _startAt,
      durationMinutes: _durationMinutes,
      openSpots: _openSpots,
      cost: _cost,
      chatPreference: _chat,
      organiser: profile == null || handle.isEmpty
          ? null
          : common.AuthorSnapshot(
              userId: profile.userId,
              handle: handle,
              displayName: profile.displayName,
              avatarUrl: profile.avatarThumbUrl,
            ),
    );
  }

  /// The Preview dialog: it follows the form while it is open.
  void _openPreview() => showAppDialog<void>(
    context: context,
    maxWidth: AppSize.dialogMax,
    builder: (dialogContext) => AppDialog(
      title: kPlanPreviewTitle,
      body: ValueListenableBuilder<pb.Beacon>(
        valueListenable: _draft,
        // The dialog pads its title and body already: the preview's lines
        // start where the title does.
        builder: (context, draft, _) =>
            PlanPreview(beacon: draft, showOrganiser: draft.hasOrganiser()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  void _cancel() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.plansPath);
    }
  }

  /// Anything the user typed or changed from the defaults.
  bool get _isDirty =>
      _title.text.trim().isNotEmpty ||
      _details.text.trim().isNotEmpty ||
      _venue.text.trim().isNotEmpty ||
      _startAt != _initialStart ||
      _activity != pb.BeaconActivity.BEACON_ACTIVITY_COFFEE ||
      _durationMinutes != _initialDuration ||
      _openSpots != _initialSpots ||
      _cost != _initialCost ||
      _chat != _initialChat ||
      _audience != _initialAudience ||
      _area != null;

  /// Toolbar Cancel, platform back and the back gesture all end here. A clean
  /// form leaves at once; a dirty one asks first. While the create is in
  /// flight there is no exit.
  Future<void> _requestExit() async {
    if (_cubit.state.busy) return;
    if (_isDirty) {
      final discard = await confirmDiscardPlan(
        context,
        title: 'Discard this plan?',
        body: 'What you entered will not be saved.',
      );
      if (!discard || !mounted) return;
      // canPop is true once _discarded is set, so the route can pop.
      setState(() => _discarded = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _cancel();
      });
      return;
    }
    _cancel();
  }

  BeaconTimeIssue? get _timeIssue => beaconStartIssue(_startAt, _now());

  bool get _canCreate =>
      beaconTitleIssue(_title.text) == null &&
      beaconDetailsIssue(_details.text) == null &&
      beaconVenueIssue(_venue.text) == null &&
      _timeIssue == null;

  Future<void> _pickDate() async {
    final now = _now();
    final picked = await widget.pickDate(
      context,
      initial: _startAt.isBefore(now) ? now : _startAt,
      first: now,
      last: now.add(kBeaconMaxLead),
    );
    if (picked == null || !mounted) return;
    _update(() {
      _quick = PlanQuickStart.custom;
      _startAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _startAt.hour,
        _startAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await widget.pickTime(
      context,
      initial: TimeOfDay.fromDateTime(_startAt),
    );
    if (picked == null || !mounted) return;
    _update(() {
      _quick = PlanQuickStart.custom;
      _startAt = DateTime(
        _startAt.year,
        _startAt.month,
        _startAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _chooseQuick(PlanQuickStart quick) {
    final start = quickStartFor(quick, _now());
    _update(() {
      _quick = quick;
      if (start != null) _startAt = start;
    });
  }

  /// "60 min · 3 spots · Free": the optional choices at a glance.
  String get _moreSummary =>
      '$_durationMinutes min · $_openSpots '
      '${_openSpots == 1 ? 'spot' : 'spots'} · ${costLabel(_cost)}'
      '${_audience.isPublic ? '' : ' · ${_audience.name}'}';

  Future<void> _pickArea() async {
    final picked = await pickPlanArea(context);
    if (picked == null || !mounted) return;
    setState(() => _area = picked);
  }

  void _remember() {
    _memory.remember(
      durationMinutes: _durationMinutes,
      openSpots: _openSpots,
      cost: _cost,
      chat: _chat,
      communityId: _audience.isPublic ? null : _audience.id,
      save: true,
    );
  }

  void _create() {
    // The clock moved since the button was enabled: re-check with it now so
    // a start that slipped under 5 minutes shows its inline copy, not the
    // server's refusal.
    if (!_canCreate) {
      setState(() {});
      return;
    }
    final request = pb.CreateBeaconRequest(
      activity: _activity,
      title: normalizeListText(_title.text),
      details: normalizeListText(_details.text),
      venue: normalizeListText(_venue.text),
      startAt: ts.Timestamp.fromDateTime(_startAt),
      durationMinutes: _durationMinutes,
      openSpots: _openSpots,
      cost: _cost,
      chatPreference: _chat,
    );
    if (_area != null && areaLabelsEnabled(context, listen: false)) {
      request.areaId = _area!.id;
    }
    if (_audience.isPublic) {
      request.public = true;
    } else {
      request.communityId = _audience.id;
    }
    _cubit.create(request);
  }

  int _left(TextEditingController c, int max) => max - beaconTextLength(c.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final moreOpen =
        (_moreOpen ?? phone) ||
        (!phone && beaconDetailsIssue(_details.text) != null);
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the content scrolls behind it and
        // ends with the bar's inset.
        bottom: false,
        child: AppMainColumn(
          child: BlocConsumer<CreateBeaconCubit, CreateBeaconState>(
            bloc: _cubit,
            listenWhen: (a, b) => a.created != b.created && b.created != null,
            listener: (context, state) {
              _remember();
              context.pushReplacement(
                AppRouter.planPath(state.created!.beacon.beaconId),
              );
            },
            builder: (context, state) {
              final busy = state.busy;
              final suggestions = _title.text.isEmpty
                  ? planTitleSuggestions(_activity)
                  : const <String>[];
              final Widget titleSuggestions = suggestions.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final suggestion in suggestions)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: AppSpacing.sm,
                                ),
                                child: ActionChip(
                                  key: ValueKey('title-suggestion-$suggestion'),
                                  visualDensity: VisualDensity.compact,
                                  label: Text(suggestion),
                                  onPressed: busy
                                      ? null
                                      : () => _title.text = suggestion,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
              final spots = PlanSpotsStepper(
                value: _openSpots,
                min: kBeaconMinSpots,
                max: kBeaconMaxSpots,
                enabled: !busy,
                onChanged: (n) => _update(() => _openSpots = n),
              );
              final details = AppLabeledField(
                label: 'Details',
                hint: 'Anything people should know? Cost, what to bring…',
                controller: _details,
                enabled: !busy,
                minLines: 2,
                maxLines: 4,
                remaining: _left(_details, kBeaconDetailsMaxLength),
                error: beaconFieldError(
                  beaconDetailsIssue(_details.text),
                  max: kBeaconDetailsMaxLength,
                ),
              );
              final audience = PlanFormSection(
                title: phone ? 'Who can join' : 'Who can see it',
                child: PlanChoiceChips<BeaconsAudience>(
                  values: _audiences,
                  selected: _audience,
                  label: (a) => a.name,
                  enabled: !busy,
                  onSelected: (a) => _update(() => _audience = a),
                ),
              );
              final cost = PlanFormSection(
                title: 'Cost',
                child: PlanChoiceChips<pb.BeaconCost>(
                  values: kPlanCosts,
                  selected: _cost,
                  label: costLabel,
                  enabled: !busy,
                  onSelected: (c) => _update(() => _cost = c),
                ),
              );
              final quickStart = PlanFormSection(
                title: 'When',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final q in PlanQuickStart.values)
                          if (q == PlanQuickStart.custom ||
                              quickStartFor(q, _now()) != null)
                            ChoiceChip(
                              label: Text(q.label),
                              selected: _quick == q,
                              onSelected: busy ? null : (_) => _chooseQuick(q),
                            ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Starts ${formatScheduledDate(_startAt)}'
                        ' at ${formatScheduledClock(_startAt)}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!phone && _timeIssue != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          beaconTimeError(_timeIssue)!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    if (!phone && _quick == PlanQuickStart.custom)
                      PlanWhenFields(
                        start: _startAt,
                        enabled: !busy,
                        onPickDate: _pickDate,
                        onPickTime: _pickTime,
                      ),
                  ],
                ),
              );
              return PopScope(
                canPop:
                    state.created != null || _discarded || (!busy && !_isDirty),
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) _requestExit();
                },
                child: Column(
                  children: [
                    AppFormHeader(
                      title: 'New plan',
                      actionLabel: 'Post plan',
                      busy: busy,
                      busySemanticsLabel: 'Creating plan',
                      onCancel: _requestExit,
                      onAction: _canCreate && !busy ? _create : null,
                      secondaryLabel: phone ? null : kPlanPreviewTitle,
                      onSecondary: phone ? null : _openPreview,
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding:
                            const EdgeInsets.all(AppSpacing.md) +
                            shellBottomInsets(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PlanFormSection(
                              title: phone ? 'Pick a plan' : 'What',
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final a
                                        in pb.BeaconActivity.values.where(
                                          (a) =>
                                              a !=
                                              pb
                                                  .BeaconActivity
                                                  .BEACON_ACTIVITY_UNSPECIFIED,
                                        ))
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: AppSpacing.sm,
                                        ),
                                        child: ChoiceChip(
                                          showCheckmark: phone ? false : null,
                                          shape: phone
                                              ? RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                )
                                              : null,
                                          selectedColor: phone
                                              ? theme
                                                    .colorScheme
                                                    .primaryContainer
                                              : null,
                                          label: phone
                                              ? SizedBox(
                                                  width: 48,
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      const SizedBox(height: 4),
                                                      Icon(
                                                        activityIcon(a),
                                                        size: 20,
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        activityLabel(a),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                      const SizedBox(height: 4),
                                                    ],
                                                  ),
                                                )
                                              : Text(activityLabel(a)),
                                          selected: a == _activity,
                                          onSelected: busy
                                              ? null
                                              : (_) => _update(
                                                  () => _activity = a,
                                                ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            AppLabeledField(
                              key: phone ? const ValueKey('field-Title') : null,
                              label: phone ? 'What’s the plan?' : 'Title',
                              hint: phone
                                  ? 'e.g. Filter coffee & sketching'
                                  : null,
                              remaining: phone
                                  ? null
                                  : _left(_title, kBeaconTitleMaxLength),
                              controller: _title,
                              enabled: !busy,
                              textInputAction: TextInputAction.next,

                              error: beaconFieldError(
                                beaconTitleIssue(_title.text),
                                max: kBeaconTitleMaxLength,
                              ),
                            ),
                            if (phone)
                              PlanWhenFields(
                                durationMinutes: _durationMinutes,
                                start: _startAt,
                                enabled: !busy,
                                onPickDate: _pickDate,
                                onPickTime: _pickTime,
                                error: _timeIssue == null
                                    ? null
                                    : beaconTimeError(_timeIssue!),
                              )
                            else ...[
                              titleSuggestions,
                              quickStart,
                            ],
                            AppLabeledField(
                              label: 'Meeting point',
                              controller: _venue,
                              enabled: !busy,
                              textInputAction: TextInputAction.done,

                              remaining: phone
                                  ? null
                                  : _left(_venue, kBeaconVenueMaxLength),
                              helper: kMeetingPointNote,
                              error: beaconFieldError(
                                beaconVenueIssue(_venue.text),
                                max: kBeaconVenueMaxLength,
                              ),
                            ),
                            if (areaLabelsEnabled(context))
                              PlanAreaField(
                                compact: true,
                                label: _area?.label,
                                enabled: !busy,
                                onPick: _pickArea,
                                onUseMine: _myArea == null ? null : _useMyArea,
                                onClear: () => setState(() => _area = null),
                              ),
                            if (phone) ...[spots, details, audience],
                            PlanMoreOptions(
                              expanded: moreOpen,
                              onToggle: () =>
                                  setState(() => _moreOpen = !moreOpen),
                              summary: _moreSummary,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (phone) quickStart else details,
                                  if (phone) titleSuggestions,
                                  // F34: Duration and Chat stay, though the
                                  // desktop design dropped them (a regression).
                                  PlanFormSection(
                                    title: 'Duration',
                                    child: PlanChoiceChips<int>(
                                      values: kBeaconDurations,
                                      selected: _durationMinutes,
                                      label: (m) => '$m min',
                                      enabled: !busy,
                                      onSelected: (m) =>
                                          _update(() => _durationMinutes = m),
                                    ),
                                  ),
                                  if (phone)
                                    cost
                                  else
                                    PlanPair(first: cost, second: spots),
                                  PlanFormSection(
                                    title: 'Chat',
                                    child: PlanChoiceChips<pb.ChatPreference>(
                                      values: const [
                                        pb.ChatPreference.CHAT_PREFERENCE_QUIET,
                                        pb
                                            .ChatPreference
                                            .CHAT_PREFERENCE_TASK_FOCUSED,
                                        pb
                                            .ChatPreference
                                            .CHAT_PREFERENCE_OPEN_TO_CHAT,
                                      ],
                                      selected: _chat,
                                      label: chatPreferenceLabel,
                                      enabled: !busy,
                                      onSelected: (c) =>
                                          _update(() => _chat = c),
                                    ),
                                  ),
                                  if (!phone) audience,
                                ],
                              ),
                            ),
                            // After the optional fields, built always so the tips stay one tap away.
                            if (phone)
                              TextButton(
                                onPressed: busy ? null : _openPreview,
                                child: const Text(kPlanPreviewTitle),
                              ),
                            PlanTipsSection(
                              expanded: _tipsOpen,
                              onToggle: () =>
                                  setState(() => _tipsOpen = !_tipsOpen),
                            ),
                            if (state.error != null) ...[
                              const SizedBox(height: AppSpacing.md),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  state.error!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.lg),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
