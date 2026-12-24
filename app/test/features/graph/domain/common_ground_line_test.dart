import 'package:dzeroth/features/graph/domain/common_ground_line.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

void main() {
  // A Thursday; only given to the function as its clock.
  final now = DateTime(2026, 6, 4, 15);

  pb.CommonPlan plan(DateTime at, {bool asked = false}) => pb.CommonPlan(
    beaconId: '1',
    title: 'Doubles',
    startAt: ts.Timestamp.fromDateTime(at.toUtc()),
    asked: asked,
  );
  common.AuthorSnapshot person(String name) =>
      common.AuthorSnapshot(userId: name, handle: name, displayName: name);
  String? line(pb.CommonGround ground, {bool hostingFirst = false}) =>
      commonGroundLine(ground, now: now, hostingFirst: hostingFirst);

  test('a plan both are in, by its day', () {
    for (final (at, day) in [
      (DateTime(2026, 6, 4, 18), 'today'),
      (DateTime(2026, 6, 5, 7), 'tomorrow'),
      (DateTime(2026, 6, 6, 7), 'on Saturday'),
      (DateTime(2026, 6, 10, 7), 'on Wednesday'),
      (DateTime(2026, 6, 11, 7), 'on Jun 11'),
    ]) {
      expect(
        line(pb.CommonGround(plan: plan(at))),
        "You're both going to Doubles $day",
      );
    }
  });

  test('one they asked to join', () {
    expect(
      line(pb.CommonGround(plan: plan(DateTime(2026, 6, 6), asked: true))),
      'Asked to join your plan Doubles',
    );
  });

  test('the plan comes first, then the community, then the people', () {
    final all = pb.CommonGround(
      plan: plan(DateTime(2026, 6, 4, 18)),
      community: pb.CommonCommunity(communityId: '2', name: 'Sketchers'),
      followedBy: [person('Ananya')],
      followedByCount: 1,
      hosting: plan(DateTime(2026, 6, 6)),
    );
    expect(line(all), "You're both going to Doubles today");
    expect(line(all..clearPlan()), 'In Sketchers with you');
    expect(line(all..clearCommunity()), 'Followed by Ananya');
    expect(
      line(
        all
          ..followedBy.clear()
          ..followedByCount = 0,
      ),
      'Hosting Doubles on Saturday',
    );
    expect(line(all..clearHosting()), isNull);
  });

  test('for people you follow, what they host comes first', () {
    final both = pb.CommonGround(
      community: pb.CommonCommunity(communityId: '2', name: 'Sketchers'),
      hosting: plan(DateTime(2026, 6, 5, 9)),
    );
    expect(line(both, hostingFirst: true), 'Hosting Doubles tomorrow');
    expect(line(both), 'In Sketchers with you');
  });

  test('followers you follow, by how many there are', () {
    String? by(int count, List<String> names) => followedByLine(
      pb.CommonGround(followedBy: names.map(person), followedByCount: count),
    );
    expect(by(2, ['Meera', 'Vikram']), 'Followed by Meera and Vikram');
    expect(
      by(3, ['Meera', 'Vikram', 'Dev']),
      'Followed by Meera, Vikram and 1 other you follow',
    );
    expect(
      by(8, ['Meera', 'Vikram', 'Dev']),
      'Followed by Meera, Vikram and 6 others you follow',
    );
    // In a list the server stops at three.
    expect(
      line(
        pb.CommonGround(
          followedBy: ['Meera', 'Vikram', 'Dev'].map(person),
          followedByCount: 3,
        ),
      ),
      'Followed by Meera, Vikram and others you follow',
    );
  });

  test('a person with no name goes by their handle', () {
    expect(
      line(
        pb.CommonGround(
          followedBy: [common.AuthorSnapshot(userId: 'x', handle: 'meera')],
          followedByCount: 1,
        ),
      ),
      'Followed by @meera',
    );
  });
}
