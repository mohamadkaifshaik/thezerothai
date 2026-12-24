import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../domain/composer_draft.dart';

/// What the composer and its draft keep of a plan.
DraftPlan draftPlanOf(pb.BeaconPreview plan) => DraftPlan(
  id: plan.beaconId,
  title: plan.title,
  activity: plan.activity.value,
  startAt: plan.hasStartAt() ? plan.startAt.toDateTime() : null,
  communityId: plan.communityId,
);

/// The card of [plan] before the post exists.
pb.BeaconPreview previewOfDraftPlan(DraftPlan plan) => pb.BeaconPreview(
  beaconId: plan.id,
  title: plan.title,
  activity: beacons.BeaconActivity.valueOf(plan.activity),
  startAt: plan.startAt == null
      ? null
      : Timestamp.fromDateTime(plan.startAt!.toUtc()),
  status: beacons.BeaconStatus.BEACON_STATUS_OPEN,
  communityId: plan.communityId.isEmpty ? null : plan.communityId,
);
