import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../settings/presentation/widgets/confirm_its_you.dart';
import '../../data/moderation_admin_repository.dart';
import '../../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import 'appeal_queue_pane.dart';
import 'case_detail_view.dart';
import 'case_queue_pane.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'queue_summary.dart';

/// Width of the queue beside the open case on wide windows.
const double kConsoleQueueWidth = 340;

/// From this width of its own the page shows both.
const double kConsoleSplitFrom = 700;

/// Asks a moderator to sign in again, over whatever is open.
ConfirmStaff _staffConfirmer(BuildContext context) =>
    ({bool again = false}) async =>
        context.mounted &&
        await confirmItsYou(
          context,
          context.read<AuthRepository>(),
          again: again,
          body: 'Your last sign-in was a while ago. Sign in again to decide.',
        );

/// The moderator console (`/moderation`): the case queue and the appeals.
/// Shown only to staff (GetStaffRole); every action is checked again by the
/// server, so a stale role only ever shows an error. From the expanded
/// breakpoint the queue and the open case sit side by side; below it a case
/// opens as its own page.
class ModerationConsoleScreen extends StatefulWidget {
  const ModerationConsoleScreen({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  State<ModerationConsoleScreen> createState() =>
      _ModerationConsoleScreenState();
}

class _ModerationConsoleScreenState extends State<ModerationConsoleScreen> {
  late final ModerationAdminRepository _repository = context
      .read<ModerationAdminRepository>();
  late final StaffRoleCubit _role = StaffRoleCubit(
    repository: _repository,
    uid: context.read<AuthBloc>().state.user?.uid ?? '',
  )..load(refresh: true);
  late final CaseQueueCubit _queue = CaseQueueCubit(repository: _repository);
  late final AppealQueueCubit _appeals = AppealQueueCubit(
    repository: _repository,
    confirmStaff: _staffConfirmer(context),
  );
  CaseDetailCubit? _detail;
  int _tab = 0;
  bool _queueLoaded = false;

  @override
  void dispose() {
    _detail?.close();
    _role.close();
    _queue.close();
    _appeals.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.settingsPath);
    }
  }

  /// [claim]: takes the case as soon as it is read.
  Future<void> _open(
    pb.ModerationCase c, {
    required bool wide,
    bool claim = false,
  }) async {
    if (wide) {
      if (_detail?.caseId == c.caseId) return;
      final old = _detail;
      final next = CaseDetailCubit(
        repository: _repository,
        caseId: c.caseId,
        onCaseChanged: _queue.caseChanged,
        confirmStaff: _staffConfirmer(context),
      );
      setState(() => _detail = next);
      await old?.close();
      await next.load();
      if (claim && !next.isClosed) await next.claim();
      return;
    }
    await context.push(AppRouter.moderationCasePath(c.caseId));
    if (mounted) await _queue.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: BlocConsumer<StaffRoleCubit, pb.StaffRole?>(
          bloc: _role,
          listener: (context, role) {
            if (StaffRoleCubit.isStaff(role) && !_queueLoaded) {
              _queueLoaded = true;
              _queue.load();
              // Its number stands on the switch and in the summary.
              _appeals.load();
            }
          },
          builder: (context, role) {
            final header = AppBackHeader(
              title: kModerationConsoleTitle,
              onBack: _back,
              showBack:
                  MediaQuery.sizeOf(context).width < AppBreakpoints.mobile,
            );
            if (role == null) {
              return Column(
                children: [
                  header,
                  const Expanded(
                    child: AppLoadingView(label: 'Loading the console'),
                  ),
                ],
              );
            }
            if (role == pb.StaffRole.STAFF_ROLE_UNSPECIFIED) {
              return Column(
                children: [
                  header,
                  Expanded(
                    child: AppStateView(
                      icon: DzIcons.warning,
                      title: "Couldn't check your access.",
                      error: true,
                      action: AppPillButton(
                        label: 'Retry',
                        variant: AppButtonVariant.outline,
                        stretch: true,
                        onPressed: () => _role.load(refresh: true),
                      ),
                    ),
                  ),
                ],
              );
            }
            if (!StaffRoleCubit.isStaff(role)) {
              return Column(
                children: [
                  header,
                  const Expanded(
                    child: AppStateView(
                      icon: DzIcons.shield,
                      title: 'This page is for moderators.',
                    ),
                  ),
                ],
              );
            }
            return MultiBlocProvider(
              providers: [
                BlocProvider.value(value: _queue),
                BlocProvider.value(value: _appeals),
              ],
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= kConsoleSplitFrom;
                  final queue = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      _tabs(),
                      Expanded(child: _list(wide)),
                    ],
                  );
                  if (!wide) return queue;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: kConsoleQueueWidth, child: queue),
                      VerticalDivider(
                        width: 1,
                        color: context.appColors.hairline,
                      ),
                      Expanded(child: _detailPane()),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _tabs() => Builder(
    builder: (context) {
      final cases = context.watch<CaseQueueCubit>().state;
      final appeals = context.watch<AppealQueueCubit>().state;
      String label(String name, PagedState<Object> s) =>
          s.loading ? name : '$name, ${queueCount(s)}';
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.smd,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: AppSegmentedChoice(
          label: 'Moderation',
          choices: [(0, label('Cases', cases)), (1, label('Appeals', appeals))],
          selected: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
      );
    },
  );

  Widget _list(bool wide) => _tab == 0
      ? CaseQueuePane(
          selectedCaseId: wide ? _detail?.caseId : null,
          onOpen: (c) => _open(c, wide: wide),
          now: widget.now,
        )
      : const AppealQueuePane();

  Widget _detailPane() {
    final detail = _detail;
    if (detail == null) {
      return QueueSummary(
        now: widget.now,
        onClaim: (c) => _open(c, wide: true, claim: true),
      );
    }
    return BlocProvider.value(
      key: ValueKey(detail.caseId),
      value: detail,
      child: CaseDetailView(now: widget.now),
    );
  }
}

/// One case as its own page (`/moderation/cases/:id`), for narrow windows
/// and links.
class ModerationCaseScreen extends StatelessWidget {
  const ModerationCaseScreen({
    super.key,
    required this.caseId,
    this.now = DateTime.now,
  });

  final String caseId;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CaseDetailCubit(
        repository: context.read<ModerationAdminRepository>(),
        caseId: caseId,
        confirmStaff: _staffConfirmer(context),
      )..load(),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: CaseDetailView(
            now: now,
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(AppRouter.moderationPath),
          ),
        ),
      ),
    );
  }
}
