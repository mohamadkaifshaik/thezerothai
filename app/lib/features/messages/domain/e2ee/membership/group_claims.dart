import 'dart:convert';
import 'dart:typed_data';

import '../../../../../core/crypto/crypto_types.dart';
import '../../../../../gen/dzeroth/keys/v1/keys.pb.dart' as pb;
import '../device/device_directory.dart';
import 'membership_rules.dart';

// The claim check (R3, [checkClaims]) for group chats (audit K-1). Group code
// lives outside the pipeline and may not import a door library, so it reaches
// the one-to-one rule through this file, which removes nothing.

/// A group key package that passed [checkGroupClaims]. No `toString`: it
/// holds a device id and a key package.
class GroupUsableClaim {
  const GroupUsableClaim({required this.deviceId, required this.keyPackage});

  /// The device id as the server knows it.
  final String deviceId;
  final Uint8List keyPackage;
}

/// The packages of one group claim that a one-to-one claim would keep
/// ([checkClaims]): the engine's inspection (`inspected[i]`, null when it
/// failed or there is no package) names the claimed device id and signature
/// key; [directory], the claimed user's list read fresh, is readable and lists
/// that id with that key, not inactive or held; the id is not [thisDeviceId]
/// and no id or key is repeated among the claims; and for another user's
/// claim ([mine] false) [ownList] is readable and does not list the id.
/// Group trees are pinned by the group's own checks, so no conversation
/// members are passed.
List<GroupUsableClaim> checkGroupClaims({
  required bool mine,
  required List<pb.ClaimedKeyPackage> claimed,
  required List<KeyPackageInfo?> inspected,
  required DeviceList directory,
  required DeviceList ownList,
  required Uint8List thisDeviceId,
}) => [
  for (final u
      in checkClaims(
        side: mine ? ClaimSide.mine : ClaimSide.theirs,
        claimed: claimed,
        inspected: inspected,
        directory: directory,
        ownList: ownList,
        members: const [],
        thisDeviceId: thisDeviceId,
      ).usable)
    GroupUsableClaim(
      deviceId: utf8.decode(u.deviceId),
      keyPackage: u.keyPackage,
    ),
];
