import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../data/moderation_admin_repository.dart';
import 'appeal_queue_pane.dart';
import 'case_detail_view.dart';
import 'case_queue_pane.dart';
import 'console_copy.dart';
import 'console_cubits.dart';

/// Width of the queue beside the open case on wide windows.
const double kConsoleQueueWidth = 400;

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
  );
  CaseDetailCubit? _detail;
  int _tab = 0;
  bool _queueLoaded = false;
  bool _appealsLoaded = false;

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

  void _selectTab(int i) {
    setState(() => _tab = i);
    if (i == 1 && !_appealsLoaded) {
      _appealsLoaded = true;
      _appeals.load();
    }
  }

  Future<void> _open(pb.ModerationCase c, {required bool wide}) async {
    if (wide) {
      if (_detail?.caseId == c.caseId) return;
      final old = _detail;
      setState(() {
        _detail = CaseDetailCubit(
          repository: _repository,
          caseId: c.caseId,
          onCaseChanged: _queue.caseChanged,
        )..load();
      });
      await old?.close();
      return;
    }
    await context.push(AppRouter.moderationCasePath(c.caseId));
    if (mounted) await _queue.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: BlocConsumer<StaffRoleCubit, pb.StaffRole?>(
          bloc: _role,
          listener: (context, role) {
            if (StaffRoleCubit.isStaff(role) && !_queueLoaded) {
              _queueLoaded = true;
              _queue.load();
            }
          },
          builder: (context, role) {
            final header = AppBackHeader(
              title: kModerationConsoleTitle,
              subtitle: StaffRoleCubit.isStaff(role)
                  ? staffRoleLabel(role!)
                  : null,
              onBack: _back,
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
                      icon: Icons.cloud_off_outlined,
                      title: "Couldn't check your access.",
                      error: true,
                      action: AppPillButton(
                        label: 'Try again',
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
                      icon: Icons.shield_outlined,
                      title: 'This page is for moderators.',
                    ),
                  ),
                ],
              );
            }
            return LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= AppBreakpoints.expanded;
                final queue = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTabBar(
                      semanticLabel: 'Moderation',
                      selectedIndex: _tab,
                      onChanged: _selectTab,
                      tabs: const [
                        AppTab(label: 'Cases'),
                        AppTab(label: 'Appeals'),
                      ],
                    ),
                    Expanded(
                      child: _tab == 0
                          ? BlocProvider.value(
                              value: _queue,
                              child: CaseQueuePane(
                                selectedCaseId: wide ? _detail?.caseId : null,
                                onOpen: (c) => _open(c, wide: wide),
                                now: widget.now,
                              ),
                            )
                          : BlocProvider.value(
                              value: _appeals,
                              child: const AppealQueuePane(),
                            ),
                    ),
                  ],
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Expanded(
                      child: !wide || _tab == 1
                          ? queue
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: kConsoleQueueWidth,
                                  child: queue,
                                ),
                                VerticalDivider(
                                  width: 1,
                                  color: context.appColors.hairline,
                                ),
                                Expanded(child: _detailPane()),
                              ],
                            ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _detailPane() {
    final detail = _detail;
    if (detail == null) {
      return const AppStateView(
        icon: Icons.fact_check_outlined,
        title: 'Pick a case to review it.',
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
      )..load(),
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(
                title: 'Case',
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRouter.moderationPath),
              ),
              Expanded(child: CaseDetailView(now: now)),
            ],
          ),
        ),
      ),
    );
  }
}
