import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_hidden_posts_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_moderation_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_moderation_log_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_pending_posts_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_requests_cubit.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Communities extends Mock implements CommunitiesRepository {}

/// A moderator's queue left open for a day: its page token has expired, and
/// asking with it again never works. The queue starts over.
void main() {
  late _Communities repo;
  late List<String> tokens;

  setUpAll(
    () => registerFallbackValue(
      pb.CommunityMemberFilter.COMMUNITY_MEMBER_FILTER_REQUESTED,
    ),
  );
  setUp(() {
    repo = _Communities();
    tokens = [];
  });

  Future<T> Function(Invocation) page<T>(T Function(String next) make) =>
      (call) async {
        final token = call.namedArguments[#pageToken] as String;
        tokens.add(token);
        if (token == 'old') {
          throw const ValidationException('expired', field: 'page_token');
        }
        return make(tokens.length == 1 ? 'old' : '');
      };

  test('requests', () async {
    when(
      () => repo.listMembers(
        communityId: '7',
        filter: any(named: 'filter'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      page(
        (next) => CommunityMembersPage(members: const [], nextPageToken: next),
      ),
    );
    final c = CommunityRequestsCubit(communityId: '7', communities: repo);
    addTearDown(c.close);
    await c.load();
    await c.loadMore();
    expect(tokens, ['', 'old', '']);
    expect(c.state.loadMoreFailed, isFalse);
  });

  test('pending posts', () async {
    when(
      () => repo.listPendingPosts(
        communityId: '7',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      page((next) => PendingPostsPage(posts: const [], nextPageToken: next)),
    );
    final c = CommunityPendingPostsCubit(communityId: '7', communities: repo);
    addTearDown(c.close);
    await c.load();
    await c.loadMore();
    expect(tokens, ['', 'old', '']);
    expect(c.state.loadMoreFailed, isFalse);
  });

  test('hidden posts', () async {
    when(
      () => repo.listHiddenPosts(
        communityId: '7',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      page(
        (next) => HiddenPostsPage(
          posts: [pb.HiddenCommunityPost(postId: '1')],
          nextPageToken: next,
        ),
      ),
    );
    final c = CommunityHiddenPostsCubit(
      communityId: '7',
      communities: repo,
      moderation: CommunityModerationCubit(communityId: '7', communities: repo),
    );
    addTearDown(c.close);
    await c.load();
    await c.loadMore();
    expect(tokens, ['', 'old', '']);
    expect(c.state.loadMoreFailed, isFalse);
  });

  test('the log', () async {
    when(
      () => repo.listModerationLog(
        communityId: '7',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      page((next) => ModerationLogPage(entries: const [], nextPageToken: next)),
    );
    final c = CommunityModerationLogCubit(
      communityId: '7',
      communities: repo,
      moderation: CommunityModerationCubit(communityId: '7', communities: repo),
    );
    addTearDown(c.close);
    await c.load();
    await c.loadMore();
    expect(tokens, ['', 'old', '']);
    expect(c.state.loadMoreFailed, isFalse);
  });
}
