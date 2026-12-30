import 'dart:async';

import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_cubit.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_drafts_repository.dart';

class _Posts extends Mock implements PostsRepository {}

void main() {
  test('paid text preserves Unicode, line and hard limits', () {
    expect(
      analyzePostDraft('\u{1F600}' * 15000, maxCodePoints: 15000).remaining,
      0,
    );
    expect(
      analyzePostDraft('a' * 3001, maxCodePoints: 3000).problem,
      PostDraftProblem.tooLong,
    );
    expect(analyzePostDraft('a' * 281).problem, PostDraftProblem.tooLong);
    expect(
      analyzePostDraft('a' * 15001, maxCodePoints: 15000).problem,
      PostDraftProblem.tooLong,
    );
    expect(
      analyzePostDraft('${'a\n' * 10}a', maxCodePoints: 15000).problem,
      PostDraftProblem.tooManyLines,
    );
  });
  test("the server's limit counts whatever its number", () {
    final draft = analyzePostDraft('a' * 9001, maxCodePoints: 9000);
    expect(draft.maxCodePoints, 9000);
    expect(draft.problem, PostDraftProblem.tooLong);
    expect(analyzePostDraft('a' * 9000, maxCodePoints: 9000).problem, isNull);
  });
  test('a limit outside the bounds counts as 280', () {
    for (final limit in [-1, 0, 279, kMaxPaidPostCodePoints + 1]) {
      expect(analyzePostDraft('a', maxCodePoints: limit).maxCodePoints, 280);
    }
  });
  test('a new post opens at the Plus limit, with drafts on', () async {
    // The limit is applied while the composer is being built. It was applied
    // before the session was known, and the page of everyone with Plus failed.
    final cubit = ComposerCubit(
      postsRepository: _Posts(),
      pending: PendingPostsCubit(),
      author: common.AuthorSnapshot(userId: 'me', handle: 'me'),
      drafts: FakeDraftsRepository(),
      uid: 'a',
      postTextLimit: () => 15000,
    );
    addTearDown(cubit.close);
    expect(cubit.state.draft.maxCodePoints, 15000);
    cubit.textChanged('a' * 300);
    expect(cubit.state.canSubmit, isTrue);
  });
  test('downgrade preserves text and blocks send before RPC', () async {
    final repo = _Posts();
    var limit = 15000;
    final changes = StreamController<Object?>();
    final cubit = ComposerCubit.reply(
      postsRepository: repo,
      replyToPostId: 'post',
      postTextLimit: () => limit,
      postPolicyChanges: changes.stream,
    );
    addTearDown(() async {
      await cubit.close();
      await changes.close();
    });
    cubit.textChanged('\u{1F600}' * 15000);
    expect(cubit.state.canSubmit, isTrue);
    limit = 280;
    changes.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.draft.codePoints, 15000);
    expect(cubit.state.canSubmit, isFalse);
    await cubit.submit();
    verifyZeroInteractions(repo);
  });
  test('send rechecks access even before a policy event arrives', () async {
    final repo = _Posts();
    var limit = 3000;
    final cubit = ComposerCubit.reply(
      postsRepository: repo,
      replyToPostId: 'post',
      postTextLimit: () => limit,
    );
    addTearDown(cubit.close);
    cubit.textChanged('a' * 3000);
    limit = 280;
    await cubit.submit();
    expect(cubit.state.canSubmit, isFalse);
    verifyZeroInteractions(repo);
  });
}
