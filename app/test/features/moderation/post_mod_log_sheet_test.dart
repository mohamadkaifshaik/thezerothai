import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dzeroth/features/moderation/presentation/post_mod_log_sheet.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/challenges.pb.dart'
    as mod_proto;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' as posts_proto;

void main() {
  testWidgets('PostModLogSheet renders empty state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PostModLogSheet(entries: []),
        ),
      ),
    );
    expect(find.text('Moderation log'), findsOneWidget);
    expect(
      find.text('No moderation actions recorded for this post.'),
      findsOneWidget,
    );
  });

  testWidgets('PostModLogSheet renders active challenge and log entries', (
    tester,
  ) async {
    final challenge = mod_proto.Challenge(
      challengeId: 'ch-1',
      postId: 'post-1',
      proposedLabel: posts_proto.ContentLabel.CONTENT_LABEL_RUMOR,
      stage: mod_proto.ChallengeStage.CHALLENGE_STAGE_PEER_VALIDATION,
      status: mod_proto.ChallengeStatus.CHALLENGE_STATUS_OPEN,
      upholdVotes: 2,
      rejectVotes: 1,
    );
    final entries = [
      mod_proto.ModLogEntry(
        entryId: 'e-1',
        kind: mod_proto.ModLogKind.MOD_LOG_KIND_CHALLENGE_OPENED,
        summary: 'Classification challenge opened for Rumor',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostModLogSheet(
            entries: entries,
            activeChallenge: challenge,
          ),
        ),
      ),
    );

    expect(find.text('Active classification challenge'), findsOneWidget);
    expect(find.text('Peer review'), findsOneWidget);
    expect(find.text('Proposed label: Rumor'), findsOneWidget);
    expect(find.text('Peer votes: 2 uphold · 1 reject'), findsOneWidget);
    expect(find.text('Challenge opened'), findsOneWidget);
    expect(
      find.text('Classification challenge opened for Rumor'),
      findsOneWidget,
    );
  });
}
