import 'package:dzeroth/features/messages/domain/first_message_openers.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final plan = graph.CommonPlan(beaconId: '1', title: 'Sunday walk');
  final trails = graph.CommonCommunity(
    communityId: '7',
    name: 'Bengaluru Trails',
  );
  final meera = common.AuthorSnapshot(handle: 'meera', displayName: 'Meera');

  test('nothing shared, nothing suggested', () {
    expect(firstMessageOpeners(null), isEmpty);
    expect(firstMessageOpeners(graph.CommonGround(userId: 'u')), isEmpty);
  });

  test('a plan first, then a community, then who you both know; three', () {
    expect(
      firstMessageOpeners(
        graph.CommonGround(
          plan: plan,
          hosting: graph.CommonPlan(beaconId: '2', title: 'Doubles'),
          community: trails,
          followedBy: [meera],
        ),
      ),
      [
        'Are you still coming to Sunday walk?',
        'Is Doubles still open?',
        'How do you like Bengaluru Trails?',
      ],
    );
    expect(
      firstMessageOpeners(
        graph.CommonGround(community: trails, followedBy: [meera]),
      ).last,
      'How do you know Meera?',
    );
  });

  test('the plan you share is not offered twice; an asker is thanked', () {
    expect(firstMessageOpeners(graph.CommonGround(plan: plan, hosting: plan)), [
      'Are you still coming to Sunday walk?',
    ]);
    expect(
      firstMessageOpeners(
        graph.CommonGround(plan: plan.deepCopy()..asked = true),
      ),
      ['Thanks for asking to join Sunday walk!'],
    );
  });

  test('a person without a name goes by the handle', () {
    expect(
      firstMessageOpeners(
        graph.CommonGround(followedBy: [common.AuthorSnapshot(handle: 'vik')]),
      ),
      ['How do you know @vik?'],
    );
  });
}
