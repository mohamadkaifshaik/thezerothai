import '../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../shared/widgets/primitives/display/app_scene.dart';

/// What a List can be about, in the order the topics are offered.
const kListTopics = [
  pb.ListTopic.LIST_TOPIC_FOOD,
  pb.ListTopic.LIST_TOPIC_OUTDOORS,
  pb.ListTopic.LIST_TOPIC_SPORTS,
  pb.ListTopic.LIST_TOPIC_ART,
  pb.ListTopic.LIST_TOPIC_CITY,
  pb.ListTopic.LIST_TOPIC_READING,
];

String listTopicLabel(pb.ListTopic topic) => switch (topic) {
  pb.ListTopic.LIST_TOPIC_FOOD => 'Food',
  pb.ListTopic.LIST_TOPIC_OUTDOORS => 'Outdoors',
  pb.ListTopic.LIST_TOPIC_SPORTS => 'Sports',
  pb.ListTopic.LIST_TOPIC_ART => 'Art',
  pb.ListTopic.LIST_TOPIC_CITY => 'City',
  pb.ListTopic.LIST_TOPIC_READING => 'Reading',
  _ => 'No topic',
};

/// The drawing of [list]: one of its topic's, else the one its id gives it.
AppSceneKind listScene(pb.ListInfo list) {
  final own = sceneOf(list.listId);
  final fitting = switch (list.topic) {
    pb.ListTopic.LIST_TOPIC_FOOD => const [AppSceneKind.food],
    pb.ListTopic.LIST_TOPIC_OUTDOORS => const [
      AppSceneKind.lake,
      AppSceneKind.hills,
    ],
    pb.ListTopic.LIST_TOPIC_SPORTS => const [
      AppSceneKind.court,
      AppSceneKind.bike,
    ],
    pb.ListTopic.LIST_TOPIC_ART => const [AppSceneKind.coffee],
    pb.ListTopic.LIST_TOPIC_CITY => const [AppSceneKind.street],
    pb.ListTopic.LIST_TOPIC_READING => const [AppSceneKind.books],
    _ => [own],
  };
  return fitting[own.index % fitting.length];
}
