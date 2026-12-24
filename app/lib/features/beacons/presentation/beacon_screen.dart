import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_tap_area.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../shared/widgets/post/menus/post_share_menu.dart'
    show targetRectOf;
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../lists/domain/list_text_rules.dart' show normalizeListText;
import '../../messages/domain/messaging_feature_flag.dart';
import '../../messages/presentation/open_conversation.dart';
import '../../messages/presentation/report_conversation.dart'
    show thankForReport;
import '../../moderation/domain/reports_feature_flag.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../data/beacons_repository.dart';
import '../domain/beacon_labels.dart';
import '../domain/beacon_text_rules.dart';
import 'beacons_error_messages.dart';
import 'bloc/beacon_detail_cubit.dart';
import 'bloc/beacon_detail_state.dart';
import 'widgets/form/plan_form_fields.dart';
import 'widgets/detail/plan_share.dart';
import 'widgets/shared/plan_skeletons.dart';
import 'widgets/detail/quick_join.dart';
import '../../../core/share/calendar_share.dart';
import '../../../core/share/share_links.dart';
import '../../../core/widgets/shell/context_pane.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../location/presentation/widgets/area_picture.dart';
import '../domain/plan_calendar.dart';
import 'widgets/cards/plan_line.dart';
import 'widgets/detail/plan_next_step.dart';
import 'widgets/detail/plan_overview.dart';
import 'widgets/detail/plan_seats_card.dart';
import 'widgets/shared/area_label.dart';

/// The NOT_FOUND text of the plan report sheet.
const kReportBeaconNotFound = "This plan isn't available to report any more.";

/// `/plans/:id` (R32, R37): the server's view of one plan, with the viewer's
/// next step pinned under it, or in a card beside it where there is room. The
/// buttons follow `ViewerState`. Every write reloads the server view (R35).
///
/// The list under it reloads when it comes back into view.
class BeaconScreen extends StatefulWidget {
  const BeaconScreen({
    super.key,
    required this.beaconId,
    this.shareCalendar = shareCalendarFile,
  });

  final String beaconId;

  /// Takes the plan as a calendar file (tests replace it).
  final ShareCalendarFile shareCalendar;

  @override
  State<BeaconScreen> createState() => _BeaconScreenState();
}

class _BeaconScreenState extends State<BeaconScreen> {
  late BeaconDetailCubit _cubit = _newCubit();
  final _note = TextEditingController();
  final _noteField = GlobalKey();
  bool _writingNote = false;
  bool _noteRequired = false;

  BeaconDetailCubit _newCubit() => BeaconDetailCubit(
    repository: context.read<BeaconsRepository>(),
    beaconId: widget.beaconId,
  )..open();

  /// Another plan in the same page: `go` from one plan to another keeps this
  /// page and hands it the new id.
  @override
  void didUpdateWidget(BeaconScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.beaconId == widget.beaconId) return;
    unawaited(_cubit.close());
    _cubit = _newCubit();
    _writingNote = false;
    _noteRequired = false;
    _note.clear();
  }

  @override
  void dispose() {
    _cubit.close();
    _note.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.plansPath);
    }
  }

  Future<void> _setSaved(bool saved) async {
    if (!await _cubit.setSaved(saved) || !mounted) return;
    ScaffoldMessenger.of(context).showAppSnack(
      saved ? 'Plan saved' : 'Removed from Saved',
      persist: false,
      action: saved
          ? SnackBarAction(
              label: 'See saved',
              onPressed: () => unawaited(
                context.push('${AppRouter.bookmarksPath}?tab=plans'),
              ),
            )
          : null,
    );
  }

  /// Gives the plan to the device as a calendar file.
  Future<void> _addToCalendar(pb.Beacon plan, Rect anchor) async {
    final file = planCalendarFile(
      plan,
      url: ShareLinksScope.maybeOf(context)?.planUrl(plan.beaconId),
    );
    try {
      await widget.shareCalendar(file, name: 'plan.ics', anchor: anchor);
    } on Object {
      if (mounted) showAppSnack(context, "Couldn't open your calendar.");
    }
  }

  /// A flag of the caller.
  bool _flag(String name) => featureEnabledSnapshot(context, name);

  Future<bool> _confirm({
    required String title,
    required String body,
    required String keep,
    required String action,
  }) async {
    final confirmed = await showAppAlertConfirm(
      context,
      title: title,
      message: body,
      confirmLabel: action,
      cancelLabel: keep,
      destructive: true,
    );
    return confirmed && mounted;
  }

  Future<void> _cancel() async {
    if (!await confirmCancelPlan(context) || !mounted) return;
    await _cubit.cancel();
  }

  void _startNote({required bool requiredNote}) {
    setState(() {
      _writingNote = true;
      _noteRequired = requiredNote;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_noteField.currentContext case final context?) {
        unawaited(
          Scrollable.ensureVisible(
            context,
            alignment: 1,
            duration: const Duration(milliseconds: 180),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      }
    });
  }

  Future<void> _send(String note) async {
    final cubit = _cubit;
    FocusScope.of(context).unfocus();
    final sent = await cubit.request(note);
    if (!mounted || cubit != _cubit) return;
    if (sent) {
      _clearNote();
    } else if (cubit.state.noteRequired &&
        (cubit.state.view?.viewer.canRequest ?? false)) {
      _startNote(requiredNote: true);
    }
  }

  void _clearNote() {
    if (!_writingNote && _note.text.isEmpty) return;
    setState(() {
      _writingNote = false;
      _noteRequired = false;
      _note.clear();
    });
  }

  Future<void> _withdraw() async {
    await _cubit.withdraw();
  }

  Future<void> _leave() async {
    if (!await _confirm(
      title: 'Leave this plan?',
      body: 'Your seat opens up for someone else.',
      keep: 'Stay',
      action: 'Leave',
    )) {
      return;
    }
    await _cubit.leave();
  }

  /// Opens [path] and reloads the view on return (an edit or a removal there).
  Future<void> _open(String path) async {
    await context.push(path);
    if (!mounted) return;
    await _cubit.load();
  }

  Future<void> _report(pb.Beacon b) async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await showReportSheet(
      context,
      targetType: ReportTargetType.REPORT_TARGET_TYPE_BEACON,
      targetId: b.beaconId,
      subject: b.title,
      notFoundMessage: kReportBeaconNotFound,
    );
    thankForReport(messenger, outcome);
  }

  /// The narrowest page with the next step beside the plan.
  static const double _besideMin = 760;
  static const double _side = 340;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BlocConsumer<BeaconDetailCubit, BeaconDetailState>(
      bloc: _cubit,
      listenWhen: (a, b) =>
          a.view?.viewer.canRequest != b.view?.viewer.canRequest ||
          (b.actionError != null && a.actionError != b.actionError),
      listener: (context, state) {
        if (!(state.view?.viewer.canRequest ?? false)) _clearNote();
        if (state.actionError case final message?) {
          showAppSnack(context, message);
        }
      },
      builder: (context, state) => SafeArea(
        // The floating bar overlays the page: the scroll view runs behind
        // it and ends with the bar's inset.
        bottom: false,
        child: state.status == BeaconDetailStatus.error
            ? Column(
                children: [
                  AppBackHeader(title: 'Plan', onBack: _back),
                  Expanded(child: _failed(state.error!)),
                ],
              )
            : Stack(
                children: [
                  Positioned.fill(
                    child: state.status == BeaconDetailStatus.ready
                        ? _page(state)
                        : const PlanDetailSkeleton(),
                  ),
                  Positioned(
                    top: AppSpacing.smd,
                    left: AppSpacing.smd,
                    right: AppSpacing.smd,
                    child: _header(state),
                  ),
                ],
              ),
      ),
    ),
  );

  /// Back, Share and the menu, on the drawing; they stay as the page scrolls.
  Widget _header(BeaconDetailState state) {
    final view = state.status == BeaconDetailStatus.ready ? state.view : null;
    return Row(
      spacing: AppSpacing.sm,
      children: [
        AppRoundAction.material(
          icon: Icons.arrow_back,
          tooltip: 'Back',
          onPressed: _back,
        ),
        const Spacer(),
        // Not on the caller's own plan: it is in My plans.
        if (view != null && (!view.viewer.canManage || view.viewer.saved))
          AppRoundAction.material(
            icon: view.viewer.saved ? Icons.bookmark : Icons.bookmark_border,
            tooltip: view.viewer.saved ? 'Remove from Saved' : 'Save plan',
            onPressed: () => unawaited(_setSaved(!view.viewer.saved)),
          ),
        if (view != null && planShareOptions(context, view) != null)
          Builder(
            builder: (context) => AppRoundAction(
              icon: DzIcons.share,
              tooltip: kSharePlanTitle,
              onPressed: () => showPlanShareMenu(
                context,
                view,
                anchor: targetRectOf(context),
              ),
            ),
          ),
        if (view != null) ?_menu(state, view),
      ],
    );
  }

  Widget? _menu(BeaconDetailState state, pb.BeaconView view) {
    final report = !view.viewer.canManage && _flag(kFeatureReports);
    // Also a button of the next step, unless a more pressing one has its
    // place at the foot of a phone.
    final leave =
        view.viewer.canLeave &&
        (_flag(kFeatureMessaging) || _checkInOpen(view));
    if (!report && !leave) return null;
    return _RoundMenu(
      child: PopupMenuButton<String>(
        tooltip: 'Plan options',
        enabled: state.busy == null,
        padding: EdgeInsets.zero,
        icon: const DzIcon(
          DzIcons.moreStroke,
          size: AppHeaderTokens.actionIcon,
          strokeWidth: 2,
        ),
        onSelected: (action) =>
            unawaited(action == 'report' ? _report(view.beacon) : _leave()),
        itemBuilder: (context) => [
          if (leave)
            const PopupMenuItem(
              value: 'leave',
              child: AppMenuItemRow(
                icon: Icons.exit_to_app,
                label: 'Leave plan',
                destructive: true,
              ),
            ),
          if (report)
            const PopupMenuItem(
              value: 'report',
              child: AppMenuItemRow(
                icon: Icons.flag_outlined,
                label: 'Report plan',
              ),
            ),
        ],
      ),
    );
  }

  Widget _failed(AppException error) => Center(
    child: error is NotFoundException
        ? const AppEmptyView(
            icon: Icons.event_busy_outlined,
            title: 'This plan is unavailable.',
          )
        : AppEmptyView(
            icon: Icons.error_outline,
            title: beaconsErrorMessage(error),
            action: AppPillButton(
              label: 'Retry',
              compact: true,
              onPressed: _cubit.open,
            ),
          ),
  );

  Widget _page(BeaconDetailState state) {
    final view = state.view!;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return LayoutBuilder(
      builder: (context, box) {
        final beside = box.maxWidth >= _besideMin;
        final step = _nextStep(context, state, beside: beside);
        final bar = beside || step?.action == null ? null : step;
        final inset = beside
            ? 0.0
            : ShellGeometry.readableInset(context, box.maxWidth);
        final gutter = phone ? AppSpacing.md : _gutter;
        return Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _cubit.load,
                child: SingleChildScrollView(
                  key: PageStorageKey(widget.beaconId),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: bar == null ? shellBottomInsets(context) : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PlanCover(
                        activity: view.beacon.activity,
                        height: phone
                            ? 180
                            : beside
                            ? 210
                            : 170,
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: gutter + inset,
                          vertical: gutter,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: _gutter,
                          children: [
                            Expanded(child: _plan(state, beside: beside)),
                            if (beside)
                              SizedBox(
                                width: _side,
                                child: _sideColumn(context, state, step),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (bar != null) PlanStepBar(bar, gutter: gutter + inset),
          ],
        );
      },
    );
  }

  static const double _gutter = 20;

  Widget _plan(BeaconDetailState state, {required bool beside}) {
    final view = state.view!;
    final viewer = view.viewer;
    final beacon = view.beacon;
    final live = _live(beacon);
    final canMessage = !viewer.canManage && _flag(kFeatureMessaging);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanOverview(
          beacon: beacon,
          faces: state.faces,
          hosted: state.hosted?.hosted ?? 0,
          goingPrivate: !viewer.canManage && !viewer.canLeave,
          onPeople: viewer.canManage || viewer.canLeave
              ? () => _open(AppRouter.planPeoplePath(widget.beaconId))
              : null,
          organiserAction: canMessage
              ? AppPillButton(
                  label: 'Message',
                  variant: AppButtonVariant.outline,
                  compact: true,
                  onPressed: _message,
                )
              : viewer.canManage && live
              ? AppPillButton(
                  label: 'Edit',
                  variant: AppButtonVariant.outline,
                  compact: true,
                  onPressed: () =>
                      _open(AppRouter.planEditPath(widget.beaconId)),
                )
              : null,
          onCalendar:
              live && beacon.startAt.toDateTime().isAfter(DateTime.now())
              ? (anchor) => unawaited(_addToCalendar(beacon, anchor))
              : null,
        ),
        if (!beside && _writingNote && viewer.canRequest) ...[
          const SizedBox(height: _gutter),
          _noteBox(state),
        ],
        if (!beside && viewer.canManage && live) ...[
          const SizedBox(height: _gutter),
          _cancelButton(state),
        ],
      ],
    );
  }

  Widget _sideColumn(
    BuildContext context,
    BeaconDetailState state,
    PlanNextStep? step,
  ) {
    final beacon = state.view!.beacon;
    final viewer = state.view!.viewer;
    final asks =
        viewer.canRequest && (_writingNote || !showsQuickJoin(context, viewer));
    final others = viewer.canManage
        ? const <pb.BeaconView>[]
        : [
            for (final v in state.hosted?.views ?? const <pb.BeaconView>[])
              if (v.beacon.beaconId != beacon.beaconId) v,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (step != null)
          PlanStepCard(step, note: asks ? _noteBox(state) : null),
        if (beacon.hasArea() && showsAreaLabel(context, beacon.area)) ...[
          AreaPicture(name: beacon.area.name, height: 190),
          Text(
            'The area only. The meeting point is shown by name.',
            style: AppTextStyles.dzMeta(Theme.of(context)),
          ),
        ],
        if (others.isNotEmpty)
          ContextPaneCard(
            title: 'More plans by ${planOrganiserName(beacon)}',
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Column(
                children: [
                  for (final view in others.take(3))
                    PlanLine(
                      key: ValueKey(view.beacon.beaconId),
                      view: view,
                      onTap: () => unawaited(
                        context.push(AppRouter.planPath(view.beacon.beaconId)),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _noteBox(BeaconDetailState state) => PlanNoteField(
    key: _noteField,
    controller: _note,
    organiser: planOrganiserName(state.view!.beacon),
    needed: _noteNeeded(state.view!.viewer),
    enabled: state.busy == null,
    onChanged: (_) => setState(() {}),
  );

  /// With one-tap join on, the people the organiser does not follow write a
  /// note; so does anyone the server asked for one.
  bool _noteNeeded(pb.ViewerState viewer) =>
      _noteRequired ||
      (quickJoinEnabled(context, listen: false) && !viewer.quickJoinAllowed);

  void _message() => unawaited(
    openConversationWith(context, _cubit.state.view!.beacon.organiser),
  );

  static bool _live(pb.Beacon b) =>
      b.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
      b.status == pb.BeaconStatus.BEACON_STATUS_FULL;

  /// Whether someone going can check in now: from 15 minutes before the plan
  /// to an hour after it.
  static bool _checkInOpen(pb.BeaconView view) {
    final plan = view.beacon;
    if (view.viewer.participantState !=
            pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED ||
        plan.status == pb.BeaconStatus.BEACON_STATUS_CANCELLED ||
        !plan.hasStartAt()) {
      return false;
    }
    final now = DateTime.now();
    final start = plan.startAt.toDateTime();
    return !now.isBefore(start.subtract(const Duration(minutes: 15))) &&
        !now.isAfter(start.add(Duration(minutes: plan.durationMinutes + 60)));
  }

  Widget _cancelButton(BeaconDetailState state) => AppPillButton(
    label: 'Cancel plan',
    variant: AppButtonVariant.outline,
    busy: state.busy == BeaconAction.cancel,
    busySemanticsLabel: 'Cancelling plan',
    onPressed: state.busy == null ? _cancel : null,
  );

  /// What this viewer can do now; null when there is nothing to say.
  PlanNextStep? _nextStep(
    BuildContext context,
    BeaconDetailState state, {
    required bool beside,
  }) {
    final view = state.view!;
    final viewer = view.viewer;
    final beacon = view.beacon;
    final idle = state.busy == null;
    final light = Theme.of(context).brightness == Brightness.light;
    final organiser = planOrganiserName(beacon);

    Widget button(
      String label,
      VoidCallback? onPressed, {
      BeaconAction? action,
      String? busyLabel,
      AppButtonVariant variant = AppButtonVariant.primary,
    }) => AppPillButton(
      label: label,
      variant: variant,
      size: AppButtonSize.large,
      busy: action != null && state.busy == action,
      busySemanticsLabel: busyLabel,
      onPressed: idle ? onPressed : null,
    );

    if (viewer.canManage && _live(beacon)) {
      return PlanNextStep(
        title: 'Your plan',
        line: 'You approve each request',
        action: button(
          'See requests',
          () => _open(AppRouter.planPeoplePath(widget.beaconId)),
        ),
        others: [_cancelButton(state)],
      );
    }
    final checkIn = _checkInOpen(view);
    if (viewer.canLeave || checkIn) {
      final leave = viewer.canLeave
          ? button(
              'Leave plan',
              _leave,
              action: BeaconAction.leave,
              busyLabel: 'Leaving plan',
              variant: AppButtonVariant.outline,
            )
          : null;
      final main = checkIn
          ? button(
              'Check in',
              _checkIn,
              action: BeaconAction.checkIn,
              busyLabel: 'Checking in',
            )
          : _flag(kFeatureMessaging)
          ? button('Open chat', _message)
          : null;
      return PlanNextStep(
        title: 'You’re going',
        line: 'See you there',
        color: light ? AppPalette.tealText : AppPalette.tealElectric,
        action: main ?? leave,
        others: [if (main != null) ?leave],
      );
    }
    if (viewer.canWithdraw) {
      return PlanNextStep(
        title: 'Requested',
        line: 'Waiting for $organiser',
        color: light ? AppPalette.amberOnLight : AppPalette.amberOnDark,
        action: button(
          'Cancel request',
          _withdraw,
          action: BeaconAction.withdraw,
          busyLabel: 'Cancelling request',
          variant: AppButtonVariant.outline,
        ),
      );
    }
    if (viewer.canRequest) {
      final note = normalizeListText(_note.text);
      final ready =
          beaconNoteIssue(note) == null &&
          (!_noteNeeded(viewer) || note.isNotEmpty);
      final quick = showsQuickJoin(context, viewer) && !_writingNote;
      final writing = _writingNote || beside;
      final (label, action) = switch ((quick, writing)) {
        (true, _) => (kPlanImIn, () => _send('')),
        (_, true) => (
          _writingNote ? 'Send request' : 'Ask to join',
          ready ? () => _send(note) : null,
        ),
        _ => ('Ask to join', () => _startNote(requiredNote: false)),
      };
      return PlanNextStep(
        title: beside
            ? 'Join this plan'
            : _writingNote
            ? 'Add a note'
            : planSpotsText(beacon),
        line: '$organiser approves each request',
        action: button(
          label,
          action,
          action: BeaconAction.request,
          busyLabel: 'Sending request',
        ),
      );
    }
    return switch (beacon.status) {
      pb.BeaconStatus.BEACON_STATUS_FULL => const PlanNextStep(
        title: 'This plan is full',
        line: 'Look again later: a spot opens when someone leaves.',
      ),
      pb.BeaconStatus.BEACON_STATUS_ENDED => const PlanNextStep(
        title: 'This plan has ended',
        line: 'There are more in Plans.',
      ),
      pb.BeaconStatus.BEACON_STATUS_CANCELLED => const PlanNextStep(
        title: 'This plan was cancelled',
        line: 'There are more in Plans.',
      ),
      _ => null,
    };
  }

  Future<void> _checkIn() async {
    if (await _cubit.checkIn() && mounted) {
      showAppSnack(context, 'Checked in');
    }
  }
}

/// A menu button drawn as an [AppRoundAction].
class _RoundMenu extends StatelessWidget {
  const _RoundMenu({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    return AppTapArea(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const CircleBorder(),
          color: light
              ? AppPalette.white
              : Theme.of(context).colorScheme.surfaceContainerHigh,
          shadows: light ? AppShadows.softRaised : null,
        ),
        child: SizedBox.square(dimension: AppHeaderTokens.action, child: child),
      ),
    );
  }
}
