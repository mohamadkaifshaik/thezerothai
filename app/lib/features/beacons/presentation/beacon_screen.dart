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
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../shared/widgets/post/menus/post_share_menu.dart'
    show targetRectOf;
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_status_pill.dart';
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
import 'beacon_people_screen.dart' show kPeopleListNote;
import 'beacons_error_messages.dart';
import 'bloc/beacon_detail_cubit.dart';
import 'bloc/beacon_detail_state.dart';
import 'bloc/plans_session.dart';
import 'plans_list_detail.dart';
import 'widgets/detail/join_note_sheet.dart';
import 'widgets/detail/plan_detail_phone.dart';
import 'widgets/detail/plan_share.dart';
import 'widgets/shared/plan_skeletons.dart';
import 'widgets/detail/plan_summary.dart';
import 'widgets/detail/quick_join.dart';

/// The NOT_FOUND text of the plan report sheet.
const kReportBeaconNotFound = "This plan isn't available to report any more.";

/// `/plans/:id` (R32, R37): the server's view of one plan. The buttons follow
/// `ViewerState`. On phones, the participation footer and inline request
/// editor follow screen 14. Every write reloads the server view (R35).
///
/// In band B the Plans list sits beside this page ([PlansMasterScope]) and
/// reloads after writes and on return from Edit or People.
class BeaconScreen extends StatefulWidget {
  const BeaconScreen({super.key, required this.beaconId});

  final String beaconId;

  @override
  State<BeaconScreen> createState() => _BeaconScreenState();
}

class _BeaconScreenState extends State<BeaconScreen> {
  late BeaconDetailCubit _cubit = _newCubit();
  final _note = TextEditingController();
  final _noteHeading = GlobalKey();
  bool _writingNote = false;
  bool _noteRequired = false;

  BeaconDetailCubit _newCubit() => BeaconDetailCubit(
    repository: context.read<BeaconsRepository>(),
    beaconId: widget.beaconId,
  )..load();

  /// Another plan in the same page: band B's list pane replaces the detail
  /// with `go`, which keeps this page and hands it the new id.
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

  /// A flag of the caller.
  bool _flag(String name) => featureEnabledSnapshot(context, name);

  Future<bool> _confirm({
    required String title,
    required String body,
    required String keep,
    required String action,
  }) async {
    final confirmed = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(keep),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  /// Band B: the list pane beside this page reloads what it shows (a
  /// cancelled plan, a seat taken, "Your plans"). Elsewhere the list reloads
  /// when it comes back into view, as before.
  ///
  /// Decided by the band, not by [PlansMasterScope]: on the way back from a
  /// pushed Edit or People the shell has not put the pane back yet.
  void _listChanged() {
    if (!mounted) return;
    final geometry = ShellGeometry.maybeOf(context);
    if (geometry == null ||
        !geometry.tablet ||
        geometry.band != ShellBand.expanded) {
      return;
    }
    context.read<PlansSession?>()?.refreshAfterWrite();
  }

  Future<void> _cancel() async {
    if (!await _confirm(
      title: 'Cancel this plan?',
      body: 'People who joined will get a notification.',
      keep: 'Keep',
      action: 'Cancel plan',
    )) {
      return;
    }
    await _cubit.cancel();
    _listChanged();
  }

  Future<void> _request() async {
    final viewer = _cubit.state.view?.viewer;
    final title = _cubit.state.view?.beacon.title ?? 'this plan';
    // `beacon_quick_join` on and the organiser does not follow the viewer:
    // the note is required.
    final noteRequired =
        quickJoinEnabled(context, listen: false) &&
        !(viewer?.quickJoinAllowed ?? false);
    final note = await showJoinNoteSheet(
      context,
      title: title,
      noteRequired: noteRequired,
    );
    if (note == null || !mounted) return;
    await _cubit.request(note);
    _listChanged();
  }

  /// "I'm in": RequestToJoin with an empty note; a `note_required` answer
  /// opens the sheet.
  Future<void> _quickJoin() async {
    await quickJoin(
      context,
      _cubit,
      title: _cubit.state.view?.beacon.title ?? 'this plan',
    );
    _listChanged();
  }

  void _startNote({required bool requiredNote}) {
    setState(() {
      _writingNote = true;
      _noteRequired = requiredNote;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_noteHeading.currentContext case final context?) {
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

  Future<void> _sendPhoneRequest(String note) async {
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
    _listChanged();
  }

  void _clearNote() {
    if (!_writingNote) return;
    setState(() {
      _writingNote = false;
      _noteRequired = false;
      _note.clear();
    });
  }

  Future<void> _withdraw() async {
    await _cubit.withdraw();
    _listChanged();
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
    _listChanged();
  }

  /// Opens [path] and reloads the view on return (an edit or a removal there).
  Future<void> _open(String path) async {
    await context.push(path);
    if (!mounted) return;
    await _cubit.load();
    _listChanged();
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

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Scaffold(
      backgroundColor: phone ? Theme.of(context).colorScheme.surface : null,
      body: BlocConsumer<BeaconDetailCubit, BeaconDetailState>(
        bloc: _cubit,
        listenWhen: (a, b) =>
            a.view?.viewer.canRequest != b.view?.viewer.canRequest ||
            (b.actionError != null && a.actionError != b.actionError),
        listener: (context, state) {
          if (!(state.view?.viewer.canRequest ?? false)) _clearNote();
          if (state.actionError case final message?) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(message)));
          }
        },
        builder: (context, state) => SafeArea(
          // The floating bar overlays the page: the scroll view runs behind
          // it and ends with the bar's inset.
          bottom: false,
          child: AppMainColumn(
            showVerticalBorders: !phone,
            child: phone
                ? Column(
                    children: [
                      _phoneHeader(state),
                      Expanded(
                        child: state.status == BeaconDetailStatus.ready
                            ? _phoneReady(context, state)
                            : _unready(state),
                      ),
                    ],
                  )
                : state.status == BeaconDetailStatus.ready
                ? SizedBox.expand(child: _wideReady(context, state))
                : Column(
                    children: [
                      AppBackHeader(
                        title: 'Plan',
                        onBack: _back,
                        // Band B: the list is beside it, so no back arrow.
                        leading: PlansMasterScope.shownOf(context)
                            ? const SizedBox(width: AppSpacing.sm)
                            : null,
                      ),
                      Expanded(child: _unready(state)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _phoneHeader(BeaconDetailState state) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final view = state.status == BeaconDetailStatus.ready ? state.view : null;
    final share = view != null && planShareOptions(context, view) != null;
    final report =
        view != null && !view.viewer.canManage && _flag(kFeatureReports);
    final leave = (view?.viewer.canLeave ?? false) && _flag(kFeatureMessaging);
    final buttonStyle = IconButton.styleFrom(
      fixedSize: const Size.square(44),
      minimumSize: const Size.square(44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: planDetailDivider(context))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 12, 1),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Row(
            spacing: 6,
            children: [
              AppTapArea(
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: _back,
                  style: buttonStyle,
                  icon: DzIcon(
                    DzIcons.back,
                    size: 22,
                    color: ink,
                    strokeWidth: 2,
                  ),
                ),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Plan',
                    style: AppTextStyles.dzTitle(theme).copyWith(
                      fontVariations: const [FontVariation('opsz', 14)],
                    ),
                  ),
                ),
              ),
              if (share)
                _PhoneHeaderAction(
                  child: Builder(
                    builder: (context) => IconButton(
                      tooltip: kSharePlanTitle,
                      style: buttonStyle,
                      icon: DzIcon(
                        DzIcons.share,
                        size: 20,
                        color: ink,
                        strokeWidth: 2,
                      ),
                      onPressed: () => showPlanShareMenu(
                        context,
                        view,
                        anchor: targetRectOf(context),
                      ),
                    ),
                  ),
                ),
              if (report || leave)
                _PhoneHeaderAction(
                  child: PopupMenuButton<String>(
                    tooltip: 'Plan options',
                    enabled: state.busy == null,
                    style: buttonStyle,
                    icon: DzIcon(
                      DzIcons.moreStroke,
                      size: 20,
                      color: ink,
                      strokeWidth: 2,
                    ),
                    onSelected: (action) {
                      if (action == 'report') {
                        unawaited(_report(view!.beacon));
                      } else {
                        unawaited(_leave());
                      }
                    },
                    itemBuilder: (context) => [
                      if (leave)
                        const PopupMenuItem(
                          value: 'leave',
                          child: AppMenuItemRow(
                            icon: Icons.exit_to_app,
                            label: 'Leave plan',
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
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The plan's menu: Report plan (reports on, not the organiser's own plan).
  Widget? _menu(BeaconDetailState state) {
    final view = state.view;
    if (view == null || view.viewer.canManage || !_flag(kFeatureReports)) {
      return null;
    }
    return _HeroButton(
      child: PopupMenuButton<String>(
        tooltip: 'Plan options',
        icon: const Icon(Icons.more_horiz, color: AppPalette.pearl),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppPlansLayout.heroButton),
        ),
        onSelected: (_) => unawaited(_report(view.beacon)),
        itemBuilder: (context) => const [
          PopupMenuItem(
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

  /// Share (the plan's link, a post or a message about it) beside the menu;
  /// null when there is nothing to offer ([planShareOptions]).
  Widget? _share(BeaconDetailState state) {
    final view = state.view;
    if (view == null || planShareOptions(context, view) == null) return null;
    return _HeroButton(child: PlanShareButton(view: view));
  }

  /// Back, Share and the menu over the hero (the designs' PlanDetail).
  Widget _heroBar(BeaconDetailState state) {
    final share = _share(state);
    final menu = _menu(state);
    final trailing = share == null && menu == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?share,
              if (share != null && menu != null)
                const SizedBox(width: AppSpacing.sm),
              ?menu,
            ],
          );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Band B: the list is beside it, so no back arrow.
        if (PlansMasterScope.shownOf(context))
          const SizedBox.shrink()
        else
          _HeroButton(
            child: IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back, color: AppPalette.pearl),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(AppPlansLayout.heroButton),
              ),
              onPressed: _back,
            ),
          ),
        ?trailing,
      ],
    );
  }

  /// The loading and failed pages (the header is drawn around them).
  Widget _unready(BeaconDetailState state) {
    if (state.status == BeaconDetailStatus.loading) {
      return const PlanDetailSkeleton();
    }
    final error = state.error!;
    if (error is NotFoundException) {
      return const Center(
        child: AppEmptyView(
          icon: Icons.event_busy_outlined,
          title: 'This plan is unavailable.',
        ),
      );
    }
    return Center(
      child: AppEmptyView(
        icon: Icons.error_outline,
        title: beaconsErrorMessage(error),
        action: AppPillButton(
          label: 'Retry',
          compact: true,
          onPressed: _cubit.load,
        ),
      ),
    );
  }

  Widget _phoneReady(BuildContext context, BeaconDetailState state) {
    final view = state.view!;
    final beacon = view.beacon;
    final viewer = view.viewer;
    final canMessage = !viewer.canManage && _flag(kFeatureMessaging);
    final live =
        beacon.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
        beacon.status == pb.BeaconStatus.BEACON_STATUS_FULL;
    final canEdit = viewer.canManage && live;
    final writing = _writingNote && viewer.canRequest;
    final footer = viewer.canRequest || viewer.canWithdraw || viewer.canLeave;
    final idle = state.busy == null;
    void message() =>
        unawaited(openConversationWith(context, beacon.organiser));
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _cubit.load,
            child: SingleChildScrollView(
              key: PageStorageKey(widget.beaconId),
              physics: const AlwaysScrollableScrollPhysics(),
              padding:
                  const EdgeInsets.fromLTRB(16, 16, 16, 24) +
                  (footer ? EdgeInsets.zero : shellBottomInsets(context)),
              child: PlanDetailPhone(
                beacon: beacon,
                faces: state.faces,
                showGoingNote: !viewer.canManage,
                organiserAction: canMessage || canEdit
                    ? PlanDetailPhoneButton(
                        label: canMessage ? 'Message' : 'Edit',
                        compact: true,
                        outline: true,
                        onPressed: canMessage
                            ? message
                            : () => _open(
                                AppRouter.planEditPath(widget.beaconId),
                              ),
                      )
                    : null,
                onPeople: viewer.canManage || viewer.canLeave
                    ? () => _open(AppRouter.planPeoplePath(widget.beaconId))
                    : null,
                note: writing
                    ? PlanDetailPhoneNote(
                        headingKey: _noteHeading,
                        controller: _note,
                        requiredNote: _noteRequired,
                        enabled: idle,
                        onChanged: (_) => setState(() {}),
                      )
                    : null,
                hostAction: canEdit
                    ? Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: AppPillButton(
                          label: 'Cancel plan',
                          variant: AppButtonVariant.outline,
                          busy: state.busy == BeaconAction.cancel,
                          busySemanticsLabel: 'Cancelling plan',
                          onPressed: idle ? _cancel : null,
                        ),
                      )
                    : _checkInAction(state),
              ),
            ),
          ),
        ),
        if (footer)
          _phoneFooter(
            context,
            state,
            writing: writing,
            onMessage: canMessage ? message : null,
          ),
      ],
    );
  }

  Widget _phoneFooter(
    BuildContext context,
    BeaconDetailState state, {
    required bool writing,
    VoidCallback? onMessage,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final view = state.view!;
    final viewer = view.viewer;
    final note = normalizeListText(_note.text);
    final remaining = planSpotsLeft(view.beacon);
    final quick = showsQuickJoin(context, viewer);
    final String subtitle;
    final String title;
    final Color titleColor;
    final String label;
    final VoidCallback? action;
    if (viewer.canLeave) {
      subtitle = 'See you there';
      title = 'You’re going';
      titleColor = light ? AppPalette.tealText : AppPalette.tealElectric;
      label = onMessage == null ? 'Leave plan' : 'Open chat';
      action = onMessage ?? _leave;
    } else if (viewer.canWithdraw) {
      subtitle = 'Waiting for ${planOrganiserName(view.beacon)}';
      title = 'Requested';
      titleColor = light ? AppPalette.amberOnLight : AppPalette.amberOnDark;
      label = 'Cancel request';
      action = _withdraw;
    } else if (writing) {
      subtitle = 'Writing your request';
      title = 'Add a note';
      titleColor = colors.onSurface;
      label = 'Send request';
      action =
          beaconNoteIssue(note) == null && (!_noteRequired || note.isNotEmpty)
          ? () => _sendPhoneRequest(note)
          : null;
    } else {
      subtitle = remaining == 1 ? '1 spot left' : '$remaining spots left';
      title = 'Open to join';
      titleColor = colors.onSurface;
      label = quick ? kPlanImIn : 'Ask to join';
      action = quick
          ? () => _sendPhoneRequest('')
          : () => _startNote(
              requiredNote: quickJoinEnabled(context, listen: false),
            );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: planDetailDivider(context))),
      ),
      child: Padding(
        padding:
            const EdgeInsets.fromLTRB(16, 13, 16, 18) +
            shellBottomInsets(context),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            spacing: 10,
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subtitle,
                        style: AppTextStyles.dzMeta(theme)
                            .copyWith(height: 16 / 13),
                      ),
                      Text(
                        title,
                        style: AppTextStyles.dzCardTitle(theme)
                            .copyWith(height: 19 / 16, color: titleColor),
                      ),
                    ],
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * .6,
                ),
                child: PlanDetailPhoneButton(
                  label: label,
                  outline:
                      viewer.canWithdraw ||
                      (viewer.canLeave && onMessage == null),
                  teal: viewer.canLeave && onMessage != null,
                  onPressed: state.busy == null ? action : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _checkInAction(BeaconDetailState state) {
    final view = state.view!;
    final plan = view.beacon;
    if (view.viewer.participantState !=
            pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED ||
        plan.status == pb.BeaconStatus.BEACON_STATUS_CANCELLED ||
        !plan.hasStartAt()) {
      return null;
    }
    final now = DateTime.now().toUtc();
    if (now.isBefore(
          plan.startAt.toDateTime().subtract(const Duration(minutes: 15)),
        ) ||
        now.isAfter(
          plan.startAt.toDateTime().add(
            Duration(minutes: plan.durationMinutes + 60),
          ),
        )) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: AppPillButton(
        label: 'Check in',
        busy: state.busy == BeaconAction.checkIn,
        busySemanticsLabel: 'Checking in',
        onPressed: state.busy != null
            ? null
            : () async {
                final ok = await _cubit.checkIn();
                if (mounted && ok) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Checked in')));
                }
              },
      ),
    );
  }

  Widget _wideReady(BuildContext context, BeaconDetailState state) =>
      RefreshIndicator(
        onRefresh: _cubit.load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: shellBottomInsets(context),
          child: _Details(
            view: state.view!,
            faces: state.faces,
            busy: state.busy,
            heroBar: _heroBar(state),
            canMessage: _flag(kFeatureMessaging),
            onMessage: () =>
                openConversationWith(context, state.view!.beacon.organiser),
            onCancel: _cancel,
            onRequest: _request,
            onQuickJoin: _quickJoin,
            onWithdraw: _withdraw,
            onLeave: _leave,
            checkIn: _checkInAction(state),
            onPeople: () => _open(AppRouter.planPeoplePath(widget.beaconId)),
            onEdit: () => _open(AppRouter.planEditPath(widget.beaconId)),
          ),
        ),
      );
}

class _PhoneHeaderAction extends StatelessWidget {
  const _PhoneHeaderAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AppTapArea(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: AppShadows.navy10,
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: SizedBox.square(dimension: 44, child: child),
    ),
  );
}

/// A 44 dp translucent circle on the hero (the designs' round buttons on the
/// navy): [child] is its icon button.
class _HeroButton extends StatelessWidget {
  const _HeroButton({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: AppPalette.pearl.withValues(alpha: 0.08),
      border: Border.all(color: AppPalette.pearl.withValues(alpha: 0.14)),
    ),
    child: child,
  );
}

/// The plan page (R12, the designs' PlanDetail and PlanDetail-Visitor):
/// [PlanSummary] (the hero with Back and the menu, the organiser row with the
/// organiser's Edit or the viewer's state and Message organiser, the
/// details), the hidden-by-moderation banner, the People card, then the
/// viewer's one action as a full-width pill with its line of explanation.
class _Details extends StatelessWidget {
  const _Details({
    required this.view,
    this.faces = const [],
    required this.busy,
    required this.heroBar,
    required this.canMessage,
    required this.onMessage,
    required this.onCancel,
    required this.onRequest,
    required this.onQuickJoin,
    required this.onWithdraw,
    required this.onLeave,
    required this.checkIn,
    required this.onPeople,
    required this.onEdit,
  });

  final pb.BeaconView view;

  /// Up to 3 people going, for the People card (empty when the viewer may not
  /// list them).
  final List<pb.Participant> faces;
  final BeaconAction? busy;
  final Widget heroBar;

  /// Messaging is on for the caller: Message organiser (not on their own
  /// plan).
  final bool canMessage;
  final VoidCallback onMessage;
  final VoidCallback onCancel;
  final VoidCallback onRequest;
  final VoidCallback onQuickJoin;
  final VoidCallback onWithdraw;
  final VoidCallback onLeave;
  final Widget? checkIn;
  final VoidCallback onPeople;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final b = view.beacon;
    final v = view.viewer;
    final live =
        b.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
        b.status == pb.BeaconStatus.BEACON_STATUS_FULL;
    final canCancel = v.canManage && live;
    final idle = busy == null;
    final viewerPill = switch (v.participantState) {
      pb.ParticipantState.PARTICIPANT_STATE_REQUESTED when v.canWithdraw =>
        'Requested',
      pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED when v.canLeave =>
        "You're going",
      _ => null,
    };
    final organiser = planOrganiserName(b);
    final mayList = v.canManage || v.canLeave;
    final quick = showsQuickJoin(context, v);
    Widget action({
      required String label,
      required AppButtonVariant variant,
      required BeaconAction kind,
      required VoidCallback onPressed,
      required String busyLabel,
      required String note,
    }) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPillButton(
            label: label,
            variant: variant,
            size: AppButtonSize.large,
            busy: busy == kind,
            busySemanticsLabel: busyLabel,
            onPressed: idle ? onPressed : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          _Footnote(note),
        ],
      ),
    );
    final message = canMessage && !v.canManage;
    final trailing = [
      if (v.canManage && live)
        AppPillButton(
          label: 'Edit',
          variant: AppButtonVariant.outline,
          compact: true,
          onPressed: onEdit,
        ),
      if (viewerPill != null)
        AppStatusPill(label: viewerPill, tone: AppStatusTone.info),
      if (message)
        AppPillButton(
          label: 'Message organiser',
          variant: AppButtonVariant.outline,
          compact: true,
          onPressed: onMessage,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanSummary(
          beacon: b,
          heroBar: heroBar,
          organiserTrailing: trailing.isEmpty
              ? null
              : Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: trailing,
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppPlansLayout.heroGutter,
            AppSpacing.md,
            AppPlansLayout.heroGutter,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (b.hidden) ...[
                const AppNoticeBanner(
                  message: 'Hidden by moderation: only you can see this plan.',
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              _PeopleCard(
                beacon: b,
                faces: faces,
                onTap: mayList ? onPeople : null,
              ),
              if (!mayList) ...[
                const SizedBox(height: AppSpacing.sm),
                const _Footnote(kPeopleListNote, center: false),
              ],
              if (v.canRequest)
                action(
                  label: quick ? kPlanImIn : 'Ask to join',
                  variant: AppButtonVariant.primary,
                  kind: BeaconAction.request,
                  onPressed: quick ? onQuickJoin : onRequest,
                  busyLabel: 'Sending request',
                  note: '$organiser approves each request.',
                ),
              if (v.canWithdraw)
                action(
                  label: 'Withdraw request',
                  variant: AppButtonVariant.outline,
                  kind: BeaconAction.withdraw,
                  onPressed: onWithdraw,
                  busyLabel: 'Withdrawing request',
                  note: '$organiser approves each request.',
                ),
              ?checkIn,
              if (v.canLeave)
                action(
                  label: 'Leave plan',
                  variant: AppButtonVariant.outline,
                  kind: BeaconAction.leave,
                  onPressed: onLeave,
                  busyLabel: 'Leaving plan',
                  note: 'Everyone going can see who else is going.',
                ),
              if (canCancel)
                action(
                  label: 'Cancel plan',
                  variant: AppButtonVariant.outline,
                  kind: BeaconAction.cancel,
                  onPressed: onCancel,
                  busyLabel: 'Cancelling plan',
                  note:
                      'You approve each request. Cancel plan asks first; '
                      'people who joined get a notification.',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A muted line of explanation under an action (or the People card).
class _Footnote extends StatelessWidget {
  const _Footnote(this.text, {this.center = true});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// "People · N going" and the open spots, as a raised card (the designs'
/// PlanDetail). With [onTap] (the organiser and the people going, who may
/// see the list) it opens People and has a chevron; otherwise it only says
/// the counts.
class _PeopleCard extends StatelessWidget {
  const _PeopleCard({
    required this.beacon,
    required this.onTap,
    this.faces = const [],
  });

  final pb.Beacon beacon;

  /// The first people going; with them the card adds the faces and "Riya and
  /// 2 others are going". Without, the title's count is all it says.
  final List<pb.Participant> faces;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = beacon;
    final open = (b.openSpots - b.acceptedCount).clamp(0, b.openSpots);
    final title = 'People · ${b.acceptedCount} going';
    final going = goingSentence(
      faces
          .map(
            (p) => p.user.displayName.isEmpty
                ? '@${p.user.handle}'
                : p.user.displayName,
          )
          .toList(),
      b.acceptedCount,
    );
    final spots = open == 1 ? '1 open spot left' : '$open open spots left';
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              Icons.people_outline,
              color: context.appColors.accentText,
              size: AppIconSize.md,
            ),
            const SizedBox(width: AppSpacing.smd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  if (faces.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      key: const ValueKey('plan-going-faces'),
                      children: [
                        AppAvatarStack(
                          total: b.acceptedCount < faces.length
                              ? faces.length
                              : b.acceptedCount,
                          maxVisible: 3,
                          items: [
                            for (final p in faces)
                              AppAvatarStackItem(
                                url: p.user.avatarUrl,
                                name: p.user.displayName.isEmpty
                                    ? '@${p.user.handle}'
                                    : p.user.displayName,
                              ),
                          ],
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            going,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                  ],
                  Text(
                    spots,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
    return Semantics(
      key: const ValueKey('plan-people-card'),
      container: true,
      button: onTap != null,
      label: [title, if (faces.isNotEmpty) going, spots].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: content,
          ),
        ),
      ),
    );
  }
}
