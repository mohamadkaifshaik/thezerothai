import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart' show Folder;
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../notifications/domain/notifications_feature_flag.dart';
import '../../../notifications/presentation/bloc/push_cubit.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/following_people_source.dart';
import '../../data/messaging_repository.dart';
import '../../data/timer_thread_poller.dart';
import '../../domain/conversation_id.dart';
import '../../presentation/thread_route_page.dart';
import '../domain/group_chats.dart';
import 'group_cubits.dart';
import 'group_info_screen.dart';
import 'group_member_picker.dart';
import 'group_thread_screen.dart';
import 'new_group_screen.dart';

/// The group chat routes (root navigator, declared before `/messages/:id`):
/// new group, one group, and its info page. The flag redirect lives in
/// `AppRouter` (`messaging` and `groups`).
///
/// They are pages of the Messages split, as a one-to-one thread is
/// ([ThreadRoutePage]): full screen on phones, inside the shell beside the
/// inbox list from 840 dp, inside the desktop shell from 1200 dp.
List<RouteBase> groupRootRoutes() => [
  GoRoute(
    path: AppRouter.groupNewPath,
    pageBuilder: (context, state) => _splitPage(state, const _NewGroupPage()),
  ),
  GoRoute(
    path: AppRouter.groupThreadTemplate,
    pageBuilder: (context, state) => _splitPage(
      state,
      _GroupPage(groupId: state.pathParameters['id']!, info: false),
    ),
  ),
  GoRoute(
    path: AppRouter.groupInfoTemplate,
    pageBuilder: (context, state) => _splitPage(
      state,
      _GroupPage(groupId: state.pathParameters['id']!, info: true),
    ),
  ),
];

/// [child] as a page of the Messages split, with the name, arguments and
/// restoration id go_router gives its default pages.
Page<void> _splitPage(GoRouterState state, Widget child) => ThreadPage<void>(
  key: state.pageKey,
  name: state.name ?? state.path,
  arguments: <String, String>{
    ...state.pathParameters,
    ...state.uri.queryParameters,
  },
  restorationId: state.pageKey.value,
  child: ThreadRoutePage(
    location: state.matchedLocation,
    folder: Folder.FOLDER_INBOX,
    thread: child,
  ),
);

String _ownUserId(BuildContext context) =>
    context.read<OnboardingBloc>().state.myUserId ?? '';

PickPeople _picker(BuildContext context) => peoplePickerOver(
  FollowingPeopleSource(
    graphRepository: context.read<GraphRepository>(),
    userId: _ownUserId(context),
  ),
);

void _backTo(BuildContext context, String fallback) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

class _NewGroupPage extends StatelessWidget {
  const _NewGroupPage();

  @override
  Widget build(BuildContext context) => NewGroupScreen(
    chats: context.read<GroupChats>(),
    pickPeople: _picker(context),
    onCreated: (group) =>
        context.pushReplacement(AppRouter.groupPath(group.id)),
    onCancel: () => _backTo(context, AppRouter.messagesPath),
  );
}

/// The poller of an open group: a one-to-one thread's, with its read limit.
GroupPollerBuilder? _poller(BuildContext context) {
  final messages = context.read<MessagingRepository?>();
  if (messages == null) return null;
  final push = context.read<PushCubit>();
  final onboarding = context.read<OnboardingBloc>();
  return (pull, {required pushed}) => TimerThreadPoller(
    pull: pull,
    rateLimitHold: messages.rateLimitHold,
    pushCoverage: () =>
        pushed() &&
        push.pushCoversThreads &&
        onboarding.state.enabledFeatures.contains(kFeatureNotifications),
  );
}

class _GroupPage extends StatelessWidget {
  const _GroupPage({required this.groupId, required this.info});

  final String groupId;
  final bool info;

  @override
  Widget build(BuildContext context) {
    if (!isConversationId(groupId)) {
      return Scaffold(
        appBar: AppBar(),
        body: const AppEmptyView(
          icon: Icons.group_off_outlined,
          title: 'This group isn\'t available',
        ),
      );
    }
    final ownUserId = _ownUserId(context);
    return BlocProvider(
      create: (context) => GroupThreadCubit(
        context.read<GroupChats>(),
        groupId,
        poller: info ? null : _poller(context),
        drafts: context.read<MessagingRepository?>()?.outbox.lease(),
      )..load(),
      // A push or sync nudge for this group applies what changed (coalesced;
      // the sync is shared with GroupChats.onPush's).
      child: BlocListener<PushCubit, PushState>(
        listenWhen: (a, b) =>
            b.groupPushes > a.groupPushes && b.lastGroupId == groupId,
        listener: (context, _) => context.read<GroupThreadCubit>().onPush(),
        child: info
            ? GroupInfoScreen(
                ownUserId: ownUserId,
                pickPeople: _picker(context),
                onBack: () => _backTo(context, AppRouter.groupPath(groupId)),
                onLeft: () => context.go(AppRouter.messagesPath),
              )
            : GroupThreadScreen(
                ownUserId: ownUserId,
                onOpenInfo: () =>
                    context.push(AppRouter.groupInfoPath(groupId)),
                onBack: () => _backTo(context, AppRouter.messagesPath),
              ),
      ),
    );
  }
}
