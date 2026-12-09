import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/app_drawer.dart' show followRequestBadgeSpoken;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../shared/widgets/post/card/post_card.dart' show postCardGutterOf;
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/user/protected_badge.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../profile/presentation/bloc/user_summary_cubit.dart';
import '../data/graph_repository.dart';
import 'bloc/user_list_cubit.dart';
import 'bloc/user_list_state.dart';
import 'graph_error_messages.dart';
import 'widgets/paged_user_list.dart';
import 'widgets/user_list_row.dart';

part 'widgets/follow_requests_phone.dart';

typedef _RequestKey = (String, DateTime);
typedef _Answer = ({bool accepted, graph.FollowState? followState});

enum _RequestAction { accept, decline, followBack, unfollow }

/// `/follow-requests`: the people who asked to follow a protected
/// account, newest first, 20 per page, each with Accept and Decline.
///
/// - One `ListFollowRequests` per open and one `RespondToFollowRequest` per
///   tap; the badge count comes from `GetMe`, not from here.
/// - Phones show the answer and follow-back action inline. Wider layouts
///   remove answered rows and report the outcome in a snackbar.
/// - A failed answer restores the pending actions and displays the error.
/// - Never flag-gated for a protected caller (the undo rule). FEATURE_DISABLED
///   or UNIMPLEMENTED shows a calm "not available" state; the repository then
///   sends no request for 10 minutes.
class FollowRequestsScreen extends StatefulWidget {
  const FollowRequestsScreen({super.key});

  @override
  State<FollowRequestsScreen> createState() => _FollowRequestsScreenState();
}

class _FollowRequestsScreenState extends State<FollowRequestsScreen> {
  static const _uuid = Uuid();

  late final GraphRepository _graph = context.read<GraphRepository>();
  late final UserListCubit _cubit = UserListCubit(
    fetchPage: _graph.listFollowRequests,
  )..loadFirstPage();

  /// Reuses the idempotency key for retries of the same action on one request.
  final Map<(_RequestKey, _RequestAction), String> _keys = {};
  final Map<_RequestKey, _Answer> _answers = {};
  final Set<_RequestKey> _followingBack = {};

  bool get _phone => MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;

  _RequestKey _requestKey(graph.UserListItem item) =>
      (item.user.userId, item.since.toDateTime());

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_phone ? AppRouter.notificationsPath : AppRouter.homePath);
    }
  }

  void _say(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _respond(graph.UserListItem item, {required bool accept}) async {
    final userId = item.user.userId;
    final request = _requestKey(item);
    if (_answers.containsKey(request)) return;
    final phone = _phone;
    setState(() => _answers[request] = (accepted: accept, followState: null));
    final keyName = (
      request,
      accept ? _RequestAction.accept : _RequestAction.decline,
    );
    final key = _keys[keyName] ??= _uuid.v4();
    final onboarding = context.read<OnboardingBloc>();
    try {
      final relationship = await _graph.respondToFollowRequest(
        requesterUserId: userId,
        accept: accept,
        idempotencyKey: key,
      );
      _keys.remove(keyName);
      onboarding.add(const OnboardingFollowRequestAnswered());
      if (!mounted) return;
      setState(() {
        _answers[request] = (
          accepted: accept,
          followState: relationship.followState,
        );
      });
      if (phone) return;
      final handle = item.user.handle;
      final followsAlready = _hasFollow(relationship.followState);
      if (accept && !followsAlready) {
        _say(
          '@$handle can now see your posts.',
          action: SnackBarAction(
            label: 'Follow back',
            onPressed: () => _followBack(userId),
          ),
        );
      } else {
        _say(accept ? 'Accepted @$handle.' : 'Declined @$handle.');
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _answers.remove(request));
      _say(followRequestErrorMessage(e, handle: item.user.handle));
    }
  }

  Future<void> _followBack(String userId) async {
    try {
      await _graph.follow(userId: userId, idempotencyKey: _uuid.v4());
    } on AppException catch (e) {
      if (!mounted) return;
      _say(relationshipErrorMessage(e));
    }
  }

  Future<void> _toggleFollowBack(_RequestKey request, _Answer answer) async {
    if (!_followingBack.add(request)) return;
    setState(() {});
    final (userId, _) = request;
    final following = _hasFollow(answer.followState);
    final keyName = (
      request,
      following ? _RequestAction.unfollow : _RequestAction.followBack,
    );
    final key = _keys[keyName] ??= _uuid.v4();
    try {
      final relationship = following
          ? await _graph.unfollow(userId: userId, idempotencyKey: key)
          : await _graph.follow(userId: userId, idempotencyKey: key);
      _keys.remove(keyName);
      if (!mounted) return;
      _answers[request] = (
        accepted: true,
        followState: relationship.followState,
      );
    } on AppException catch (e) {
      if (mounted) _say(relationshipErrorMessage(e));
    } finally {
      _followingBack.remove(request);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = _phone;
    final showNotice =
        phone &&
        context.select(
          (OnboardingBloc bloc) => bloc.state.profile?.isPrivate == true,
        );
    return Scaffold(
      body: SafeArea(
        bottom: phone,
        child: AppMainColumn(
          showVerticalBorders: !phone,
          child: Column(
            children: [
              if (phone)
                _PhoneHeader(onBack: _back)
              else
                _Header(onBack: _back),
              Expanded(
                child: BlocBuilder<UserListCubit, UserListState>(
                  bloc: _cubit,
                  buildWhen: (a, b) =>
                      (a.error is FeatureDisabledException) !=
                      (b.error is FeatureDisabledException),
                  builder: (context, state) {
                    if (state.error is FeatureDisabledException) {
                      return const Center(
                        child: SingleChildScrollView(
                          child: AppEmptyView(
                            icon: Icons.person_add_alt_outlined,
                            title: "Follow requests aren't available right now",
                            subtitle: 'Please try again in a little while.',
                          ),
                        ),
                      );
                    }
                    return PagedUserList(
                      cubit: _cubit,
                      emptyMessage: 'No follow requests',
                      emptyIcon: Icons.person_add_alt_outlined,
                      header: showNotice ? const _PrivacyNotice() : null,
                      itemFilter: phone
                          ? null
                          : (item) => !_answers.containsKey(_requestKey(item)),
                      rowBuilder: phone ? _phoneRow : _wideRow,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneRow(BuildContext context, graph.UserListItem item) {
    final request = _requestKey(item);
    final answer = _answers[request];
    return _PhoneRequestRow(
      key: ValueKey(request),
      item: item,
      answer: answer,
      onAccept: () => _respond(item, accept: true),
      onDecline: () => _respond(item, accept: false),
      onFollowBack: answer == null || _followingBack.contains(request)
          ? null
          : () => _toggleFollowBack(request, answer),
    );
  }

  Widget _wideRow(BuildContext context, graph.UserListItem item) => UserListRow(
    key: ValueKey(item.user.userId),
    item: item,
    avatarRadius: 23,
    avatarGap: AppSpacing.smd,
    horizontalInset: postCardGutterOf(context),
    verticalInset: AppSpacing.smd,
    showDivider: false,
    handleStyle: Theme.of(context).textTheme.bodySmall,
    trailing: _AnswerButtons(
      handle: item.user.handle,
      onAccept: () => _respond(item, accept: true),
      onDecline: () => _respond(item, accept: false),
    ),
  );
}

bool _hasFollow(graph.FollowState? state) =>
    state == graph.FollowState.FOLLOW_STATE_FOLLOWING ||
    state == graph.FollowState.FOLLOW_STATE_REQUESTED;

/// The page header (dz.css `.bar` with `.sub`): "Follow requests" and,
/// while there are any, "N pending" from `GetMe` under it (0 RPCs). Spoken
/// as one heading.
class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final count = context.select(
      (OnboardingBloc bloc) => bloc.state.pendingFollowRequestCount,
    );
    return AppBackHeader(
      title: 'Follow requests',
      subtitle: count > 0 ? followRequestBadgeSpoken(count) : null,
      onBack: onBack,
    );
  }
}

/// Labeled request actions in the tablet and desktop list.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({
    required this.handle,
    required this.onAccept,
    required this.onDecline,
  });

  final String handle;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    // The row gives its actions an unbounded width, so the cap comes from the
    // screen: at a large text scale the two buttons stack instead of running
    // off the row.
    final width = MediaQuery.sizeOf(context).width;
    final maxWidth = width - 2 * AppSpacing.md;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        alignment: WrapAlignment.end,
        children: [
          Semantics(
            button: true,
            label: 'Decline follow request from @$handle',
            excludeSemantics: true,
            onTap: onDecline,
            child: AppPillButton(
              label: 'Decline',
              variant: AppButtonVariant.outline,
              compact: true,
              onPressed: onDecline,
            ),
          ),
          Semantics(
            button: true,
            label: 'Accept follow request from @$handle',
            excludeSemantics: true,
            onTap: onAccept,
            child: AppPillButton(
              label: 'Accept',
              compact: true,
              onPressed: onAccept,
            ),
          ),
        ],
      ),
    );
  }
}
