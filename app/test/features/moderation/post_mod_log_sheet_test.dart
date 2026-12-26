import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/moderation/domain/post_log.dart';
import 'package:dzeroth/features/moderation/presentation/post_mod_log_sheet.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/challenges.pb.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

void main() {
  final monday = DateTime(2026, 12, 21, 9, 10);
  Timestamp at(Duration after) =>
      Timestamp.fromDateTime(monday.add(after).toUtc());

  final opened = ModLogEntry(
    kind: ModLogKind.MOD_LOG_KIND_CHALLENGE_OPENED,
    summary: 'Classification challenged: RUMOR -> FACT',
    label: ContentLabel.CONTENT_LABEL_FACT,
    createdAt: at(Duration.zero),
  );
  final replied = ModLogEntry(
    kind: ModLogKind.MOD_LOG_KIND_AUTHOR_REPLIED,
    text: 'The notice is linked.',
    createdAt: at(const Duration(hours: 7)),
  );
  ModLogEntry resolved({
    required bool changed,
    required ModLogDecider by,
    int uphold = 0,
    int reject = 0,
  }) => ModLogEntry(
    kind: ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED,
    label: changed
        ? ContentLabel.CONTENT_LABEL_FACT
        : ContentLabel.CONTENT_LABEL_RUMOR,
    labelChanged: changed,
    decidedBy: by,
    upholdVotes: uphold,
    rejectVotes: reject,
    createdAt: at(const Duration(hours: 25)),
  );

  List<String> words(GetPostModLogResponse log) => [
    for (final s in postLogSteps(log)) '${s.title} | ${s.detail}',
  ];

  test('oldest first, in plain words, never the server line', () {
    final log = GetPostModLogResponse(
      entries: [
        resolved(changed: true, by: ModLogDecider.MOD_LOG_DECIDER_MODERATOR),
        replied,
        opened,
      ],
    );
    expect(words(log), [
      'Challenged by a reader | They say it should be Fact',
      'Author replied | The notice is linked.',
      'Label changed to Fact | Decided by a moderator',
    ]);
  });

  test('the winning side of a vote comes first', () {
    String vote(bool changed, int uphold, int reject) => words(
      GetPostModLogResponse(
        entries: [
          resolved(
            changed: changed,
            by: ModLogDecider.MOD_LOG_DECIDER_READERS,
            uphold: uphold,
            reject: reject,
          ),
        ],
      ),
    ).single;
    expect(vote(true, 3, 1), 'Label changed to Fact | By reader vote, 3 to 1');
    expect(vote(false, 1, 3), 'Label stays Rumor | By reader vote, 3 to 1');
  });

  test('an open challenge ends the timeline with who is asked now', () {
    List<String> open(ChallengeStage stage) => words(
      GetPostModLogResponse(
        entries: [opened],
        activeChallenge: Challenge(stage: stage),
      ),
    );
    expect(
      open(ChallengeStage.CHALLENGE_STAGE_AUTHOR_RESPONSE).last,
      startsWith('Waiting for the author'),
    );
    expect(
      open(ChallengeStage.CHALLENGE_STAGE_PEER_VALIDATION).last,
      startsWith('Readers are voting'),
    );
    expect(
      open(ChallengeStage.CHALLENGE_STAGE_OPERATOR_REVIEW).last,
      startsWith('A moderator will decide'),
    );
  });

  test('an entry from before the facts says no more than it knows', () {
    final old = GetPostModLogResponse(
      entries: [
        ModLogEntry(
          kind: ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED,
          summary: 'Operator resolved challenge: UPHELD (a private note)',
        ),
      ],
    );
    expect(words(old), ['Challenge settled | ']);
  });

  Future<void> pump(
    WidgetTester tester,
    Future<GetPostModLogResponse> Function() load,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostLogSheet(load: load, now: () => DateTime(2026, 12, 23, 12)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('says when: the weekday within a week, then the day', (
    tester,
  ) async {
    await pump(
      tester,
      () async => GetPostModLogResponse(
        entries: [
          opened,
          ModLogEntry(
            kind: ModLogKind.MOD_LOG_KIND_LABEL_SET,
            label: ContentLabel.CONTENT_LABEL_RUMOR,
            createdAt: Timestamp.fromDateTime(DateTime(2026, 12, 1, 12)),
          ),
        ],
      ),
    );
    expect(find.text(kPostLogTitle), findsOneWidget);
    expect(find.textContaining('Mon, 9:10'), findsOneWidget);
    expect(find.text('Label set to Rumor'), findsOneWidget);
    expect(find.text('Dec 1'), findsOneWidget);
  });

  testWidgets('nothing yet says so', (tester) async {
    await pump(tester, () async => GetPostModLogResponse());
    expect(find.textContaining('Nothing yet'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('a failed read is said, and tried again', (tester) async {
    var calls = 0;
    await pump(tester, () async {
      if (calls++ == 0) throw const NetworkException('raw');
      return GetPostModLogResponse(entries: [opened]);
    });
    expect(find.textContaining('raw'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Challenged by a reader'), findsOneWidget);
  });
}
