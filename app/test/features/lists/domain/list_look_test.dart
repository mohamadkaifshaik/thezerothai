import 'package:dzeroth/features/lists/domain/list_look.dart';
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every topic of the server is offered, with a name of its own', () {
    expect(kListTopics.toSet(), {
      for (final t in pb.ListTopic.values)
        if (t != pb.ListTopic.LIST_TOPIC_UNSPECIFIED) t,
    });
    expect({
      for (final t in kListTopics) listTopicLabel(t),
    }, hasLength(kListTopics.length));
  });

  test('a topic draws its own pictures, no topic the one of the id', () {
    Set<AppSceneKind> scenes(pb.ListTopic topic) => {
      for (var i = 0; i < 100; i++)
        listScene(pb.ListInfo(listId: '$i', topic: topic)),
    };
    expect(scenes(pb.ListTopic.LIST_TOPIC_FOOD), {AppSceneKind.food});
    expect(scenes(pb.ListTopic.LIST_TOPIC_OUTDOORS), {
      AppSceneKind.lake,
      AppSceneKind.hills,
    });
    expect(scenes(pb.ListTopic.LIST_TOPIC_SPORTS), {
      AppSceneKind.court,
      AppSceneKind.bike,
    });
    expect(listScene(pb.ListInfo(listId: '7')), sceneOf('7'));
  });
}
