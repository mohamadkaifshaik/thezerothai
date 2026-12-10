import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../notifications/presentation/bloc/push_cubit.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/following_people_source.dart';
import '../../domain/conversation_id.dart';
import '../domain/group_chats.dart';
import 'group_cubits.dart';
import 'group_info_screen.dart';
import 'group_member_picker.dart';
import 'group_thread_screen.dart';
import 'new_group_screen.dart';

/// The group chat routes (root navigator, declared before `/messages/:id`):
/// new group, one group, and its info page. The flag redirect lives in
/// `AppRouter` (`messaging` and `groups`).
List<RouteBase> groupRootRoutes() => [
  GoRoute(
    path: AppRouter.groupNewPath,
    builder: (context, state) => _NewGroupPage(key: state.pageKey),
  ),
  GoRoute(
    path: AppRouter.groupThreadTemplate,
    builder: (context, state) => _GroupPage(
      key: state.pageKey,
      groupId: state.pathParameters['id']!,
      info: false,
    ),
  ),
  GoRoute(
    path: AppRouter.groupInfoTemplate,
    builder: (context, state) => _GroupPage(
      key: state.pageKey,
      groupId: state.pathParameters['id']!,
      info: true,
    ),
  ),
];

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
  const _NewGroupPage({super.key});

  @override
  Widget build(BuildContext context) => NewGroupScreen(
    chats: context.read<GroupChats>(),
    pickPeople: _picker(context),
    onCreated: (group) =>
        context.pushReplacement(AppRouter.groupPath(group.id)),
    onCancel: () => _backTo(context, AppRouter.messagesPath),
  );
}

class _GroupPage extends StatelessWidget {
  const _GroupPage({super.key, required this.groupId, required this.info});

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
      create: (context) =>
          GroupThreadCubit(context.read<GroupChats>(), groupId)..load(),
      // A push or sync nudge for this group reloads it (the pipeline has
      // already pulled; see GroupChats.onPush).
      child: BlocListener<PushCubit, PushState>(
        listenWhen: (a, b) =>
            b.groupPushes > a.groupPushes && b.lastGroupId == groupId,
        listener: (context, _) => context.read<GroupThreadCubit>().load(),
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
