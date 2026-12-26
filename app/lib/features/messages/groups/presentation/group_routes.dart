import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'group_photo_upload.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart'
    show BeaconView, MyBeaconsRole, ParticipantState;
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart' show Folder;
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../auth/presentation/widgets/auth_gate.dart';
import '../../../beacons/domain/beacons_feature_flag.dart';
import '../../../beacons/presentation/widgets/plan_picker.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../notifications/domain/notifications_feature_flag.dart';
import '../../../notifications/presentation/bloc/push_cubit.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/following_people_source.dart';
import '../../data/messaging_repository.dart';
import '../../data/timer_thread_poller.dart';
import '../../domain/conversation_id.dart';
import '../../domain/message_search.dart' show kFeatureMessageSearch;
import '../../domain/people_source.dart';
import '../../presentation/message_dialog.dart';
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
/// New group is a dialog over the page, as New message is; the others are
/// pages of the Messages split, as a one-to-one thread is ([ThreadRoutePage]):
/// full screen on phones, inside the shell beside the
/// inbox list from 840 dp, inside the desktop shell from 1200 dp.
List<RouteBase> groupRootRoutes() => [
  GoRoute(
    path: AppRouter.groupNewPath,
    pageBuilder: (context, state) => MessageDialogPage(
      key: state.pageKey,
      builder: (_) => const AuthGate(child: _NewGroupPage()),
    ),
  ),
  GoRoute(
    path: AppRouter.groupThreadTemplate,
    pageBuilder: (context, state) => _splitPage(
      state,
      _GroupPage(
        groupId: state.pathParameters['id']!,
        info: false,
        goTo: state.uri.queryParameters['m'],
      ),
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

PeopleSource _following(BuildContext context) => FollowingPeopleSource(
  graphRepository: context.read<GraphRepository>(),
  userId: _ownUserId(context),
);

/// The plan a group is about: one the viewer hosts or goes to.
Future<BeaconView?> pickGroupPlan(BuildContext context) => showPlanPicker(
  context,
  role: MyBeaconsRole.MY_BEACONS_ROLE_ALL,
  offered: (view) =>
      view.viewer.canManage ||
      view.viewer.participantState ==
          ParticipantState.PARTICIPANT_STATE_ACCEPTED,
  empty: 'You have no plans coming up. Plans you host or go to show here.',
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
  Widget build(BuildContext context) {
    final profile = context.read<OnboardingBloc>().state.profile;
    return NewGroupScreen(
      photo: GroupPhotoUpload.maybeOf(context),
      chats: context.read<GroupChats>(),
      people: _following(context),
      own: profile == null
          ? null
          : common.AuthorSnapshot(
              userId: profile.userId,
              handle: profile.handle,
              displayName: profile.displayName,
              avatarUrl: profile.avatarThumbUrl,
            ),
      pickPlan: isFeatureEnabled(context, kFeatureBeacons)
          ? pickGroupPlan
          : null,
      onCreated: (group) =>
          context.pushReplacement(AppRouter.groupPath(group.id)),
      onCancel: () => _backTo(context, AppRouter.messagesPath),
    );
  }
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

class _GroupPage extends StatefulWidget {
  const _GroupPage({required this.groupId, required this.info, this.goTo});

  final String groupId;
  final bool info;

  /// A message to open the thread at (a search result's `?m=`).
  final String? goTo;

  @override
  State<_GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<_GroupPage> {
  GroupPhotoUpload? _photo;
  late final ValueNotifier<String?> _goTo = ValueNotifier(_known(widget.goTo));

  static String? _known(String? id) =>
      id != null && isConversationId(id) ? id : null;

  @override
  void didUpdateWidget(_GroupPage old) {
    super.didUpdateWidget(old);
    if (widget.goTo != old.goTo) _goTo.value = _known(widget.goTo);
  }

  @override
  void dispose() {
    _goTo.dispose();
    super.dispose();
  }

  Future<void> _openInfo() async {
    final found = await context.push<String>(
      AppRouter.groupInfoPath(widget.groupId),
    );
    if (mounted && found != null) _goTo.value = found;
  }

  Future<void> _searchHere() async {
    final found = await searchGroupMessages(context, widget.groupId);
    if (mounted && found != null) _goTo.value = found;
  }

  void _found(String messageId) => context.canPop()
      ? context.pop(messageId)
      : context.go(
          Uri(
            path: AppRouter.groupPath(widget.groupId),
            queryParameters: {'m': messageId},
          ).toString(),
        );

  @override
  Widget build(BuildContext context) {
    final groupId = widget.groupId;
    if (!isConversationId(groupId)) {
      return Scaffold(
        appBar: const AppPageBar(title: 'Group'),
        body: const AppEmptyView(
          icon: DzIcons.people,
          title: 'This group isn\'t available',
        ),
      );
    }
    final ownUserId = _ownUserId(context);
    final canSearch = isFeatureEnabled(context, kFeatureMessageSearch);
    return BlocProvider(
      create: (context) => GroupThreadCubit(
        context.read<GroupChats>(),
        groupId,
        poller: widget.info ? null : _poller(context),
        drafts: context.read<MessagingRepository?>()?.outbox.lease(),
      )..load(),
      // A push or sync nudge for this group applies what changed (coalesced;
      // the sync is shared with GroupChats.onPush's).
      child: BlocListener<PushCubit, PushState>(
        listenWhen: (a, b) =>
            b.groupPushes > a.groupPushes && b.lastGroupId == groupId,
        listener: (context, _) => context.read<GroupThreadCubit>().onPush(),
        child: widget.info
            ? GroupInfoScreen(
                ownUserId: ownUserId,
                photo: _photo ??= GroupPhotoUpload.maybeOf(context),
                pickPeople: peoplePickerOver(_following(context)),
                pickPlan: isFeatureEnabled(context, kFeatureBeacons)
                    ? pickGroupPlan
                    : null,
                onBack: () => _backTo(context, AppRouter.groupPath(groupId)),
                onLeft: () => context.go(AppRouter.messagesPath),
                onFound: canSearch ? _found : null,
              )
            : GroupThreadScreen(
                ownUserId: ownUserId,
                goTo: _goTo,
                onSearch: canSearch ? () => unawaited(_searchHere()) : null,
                onOpenInfo: () => unawaited(_openInfo()),
                onBack: () => _backTo(context, AppRouter.messagesPath),
              ),
      ),
    );
  }
}
