import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/community_requests_screen.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockGraph extends Mock implements GraphRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

final _now = DateTime.now();

pb.CommunityMember _request(String uid, String handle, {int hoursAgo = 1}) =>
    pb.CommunityMember(
      user: graph.UserListItem(
        user: common.AuthorSnapshot(
          userId: uid,
          handle: handle,
          displayName: 'Person $handle',
        ),
        since: ts.Timestamp.fromDateTime(
          _now.subtract(Duration(hours: hoursAgo)).toUtc(),
        ),
      ),
      role: pb.CommunityRole.COMMUNITY_ROLE_REQUESTED,
    );

void main() {
  late _MockCommunities communities;

  setUpAll(() {
    registerFallbackValue(pb.MemberRoleAction.MEMBER_ROLE_ACTION_UNSPECIFIED);
    registerFallbackValue(
      pb.CommunityMemberFilter.COMMUNITY_MEMBER_FILTER_UNSPECIFIED,
    );
  });

  late _MockGraph graphRepository;
  final onboarding = _MockOnboarding();
  setUp(() {
    when(() => onboarding.state)
        .thenReturn(const OnboardingState(enabledFeatures: {'graph'}));
    communities = _MockCommunities();
    graphRepository = _MockGraph();
    when(
      () => graphRepository.commonGround(any(), hosting: any(named: 'hosting')),
    ).thenAnswer((_) async => const []);
  });

  void stubPage(List<pb.CommunityMember> rows, {Object? error}) {
    when(
      () => communities.listMembers(
        communityId: any(named: 'communityId'),
        filter: any(named: 'filter'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async {
      if (error != null) throw error;
      return CommunityMembersPage(members: rows);
    });
  }

  void stubAnswer({Object? error}) {
    when(
      () => communities.setMemberRole(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: any(named: 'communityId'),
        userId: any(named: 'userId'),
        action: any(named: 'action'),
      ),
    ).thenAnswer((_) async {
      if (error != null) throw error;
      return pb.SetMemberRoleResponse();
    });
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800)}) =>
      pumpThemed(
        tester,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CommunitiesRepository>.value(value: communities),
            RepositoryProvider<GraphRepository>.value(value: graphRepository),
          ],
          child: BlocProvider<OnboardingBloc>.value(
            value: onboarding,
            child: CommunityRequestsScreen(communityId: '77', now: _now),
          ),
        ),
        size: size,
        useScaffold: false,
      );

  testWidgets('lists the requests oldest first with the REQUESTED filter', (
    tester,
  ) async {
    stubPage([_request('u1', 'asha', hoursAgo: 3), _request('u2', 'ben')]);
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Person asha'), findsOneWidget);
    expect(find.text('@asha · Asked 3h'), findsOneWidget);
    expect(find.text('Approve'), findsNWidgets(2));
    expect(find.text('Decline'), findsNWidgets(2));
    verify(
      () => communities.listMembers(
        communityId: '77',
        filter: pb.CommunityMemberFilter.COMMUNITY_MEMBER_FILTER_REQUESTED,
        pageSize: any(named: 'pageSize'),
        pageToken: '',
      ),
    ).called(1);
    expectNoOverflow(tester);
  });

  testWidgets('a person says what you share', (tester) async {
    stubPage([_request('u1', 'asha'), _request('u2', 'ben')]);
    when(() => graphRepository.commonGround(['u1', 'u2'], hosting: false))
        .thenAnswer(
          (_) async => [
            graph.CommonGround(
              userId: 'u2',
              community: graph.CommonCommunity(
                communityId: '1',
                name: 'Quiet Readers',
              ),
            ),
          ],
        );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('In Quiet Readers with you'), findsOneWidget);
    expectNoOverflow(tester);
  });

  testWidgets('Approve and Decline send their action and take the row out', (
    tester,
  ) async {
    stubPage([_request('u1', 'asha'), _request('u2', 'ben')]);
    stubAnswer();
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Approve Person asha'));
    await tester.pumpAndSettle();
    expect(find.text('Person asha'), findsNothing);
    expect(find.text('Person asha is now a member.'), findsOneWidget);
    verify(
      () => communities.setMemberRole(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '77',
        userId: 'u1',
        action: pb.MemberRoleAction.MEMBER_ROLE_ACTION_APPROVE_REQUEST,
      ),
    ).called(1);
    await tester.tap(find.bySemanticsLabel('Decline Person ben'));
    await tester.pumpAndSettle();
    expect(find.text('Person ben'), findsNothing);
    expect(find.text('No requests'), findsOneWidget);
    verify(
      () => communities.setMemberRole(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '77',
        userId: 'u2',
        action: pb.MemberRoleAction.MEMBER_ROLE_ACTION_DECLINE_REQUEST,
      ),
    ).called(1);
  });

  testWidgets('a refused approval keeps the row and says why', (tester) async {
    stubPage([_request('u1', 'asha')]);
    stubAnswer(
      error: const LimitReachedException(
        'limit reached',
        quota: 'communities_joined',
      ),
    );
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Approve Person asha'));
    await tester.pumpAndSettle();
    expect(find.text('Person asha'), findsOneWidget);
    expect(find.textContaining('You can join up to'), findsOneWidget);
  });

  testWidgets('a non-moderator sees the refusal as a sentence', (tester) async {
    stubPage(
      const [],
      error: CommunityForbiddenException(CommunityForbiddenReason.notModerator),
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Only moderators can do that.'), findsOneWidget);
  });

  testWidgets('rows fit a narrow phone and a wide pane', (tester) async {
    stubPage([_request('u1', 'a-very-long-handle-for-a-narrow-row')]);
    for (final size in const [Size(320, 640), Size(1024, 768)]) {
      await open(tester, size: size);
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      // The compact pill's tap box is the full 48 dp.
      final approve = find.widgetWithText(AppPillButton, 'Approve');
      expect(tester.getSize(approve.first).height, greaterThanOrEqualTo(48));
    }
  });
}
