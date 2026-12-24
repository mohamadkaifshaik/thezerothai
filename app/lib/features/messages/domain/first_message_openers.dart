import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;

/// Words to begin with, made from what the two people share: a plan first,
/// then a community, then someone they both know. At most three, none when
/// there is nothing to go by. They are put in the field, never sent.
List<String> firstMessageOpeners(graph.CommonGround? ground) {
  if (ground == null) return const [];
  final known = ground.followedBy.firstOrNull;
  final name = known == null
      ? ''
      : known.displayName.isEmpty
      ? '@${known.handle}'
      : known.displayName;
  return [
    if (ground.hasPlan())
      ground.plan.asked
          ? 'Thanks for asking to join ${ground.plan.title}!'
          : 'Are you still coming to ${ground.plan.title}?',
    if (ground.hasHosting() && ground.hosting.beaconId != ground.plan.beaconId)
      'Is ${ground.hosting.title} still open?',
    if (ground.hasCommunity()) 'How do you like ${ground.community.name}?',
    if (name.isNotEmpty) 'How do you know $name?',
  ].take(3).toList();
}
