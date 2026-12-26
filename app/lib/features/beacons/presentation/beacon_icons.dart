import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/widgets/primitives/display/app_scene.dart';

/// The icon for a plan's activity. An unknown or UNSPECIFIED value reads as
/// the generic event icon.
DzIconData activityIcon(pb.BeaconActivity a) => switch (a) {
  pb.BeaconActivity.BEACON_ACTIVITY_COFFEE => DzIcons.cup,
  pb.BeaconActivity.BEACON_ACTIVITY_MEAL => DzIcons.fork,
  pb.BeaconActivity.BEACON_ACTIVITY_STUDY => DzIcons.book,
  pb.BeaconActivity.BEACON_ACTIVITY_SPORTS => DzIcons.ball,
  pb.BeaconActivity.BEACON_ACTIVITY_WALK => DzIcons.walk,
  pb.BeaconActivity.BEACON_ACTIVITY_SHOPPING => DzIcons.bag,
  _ => DzIcons.plans,
};

/// The drawing for a plan's activity.
AppSceneKind activityScene(pb.BeaconActivity a) => switch (a) {
  pb.BeaconActivity.BEACON_ACTIVITY_COFFEE => AppSceneKind.coffee,
  pb.BeaconActivity.BEACON_ACTIVITY_MEAL => AppSceneKind.food,
  pb.BeaconActivity.BEACON_ACTIVITY_STUDY => AppSceneKind.books,
  pb.BeaconActivity.BEACON_ACTIVITY_SPORTS => AppSceneKind.court,
  pb.BeaconActivity.BEACON_ACTIVITY_WALK => AppSceneKind.lake,
  pb.BeaconActivity.BEACON_ACTIVITY_SHOPPING => AppSceneKind.street,
  _ => AppSceneKind.hills,
};
