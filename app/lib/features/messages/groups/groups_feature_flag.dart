/// Name of the group chats flag in `GetMeResponse.enabled_features`
/// (`FEATURE_GROUPS`) and the `metadata["feature"]` of its FEATURE_DISABLED
/// answer. Never hardcode `'groups'` anywhere else.
const kFeatureGroups = 'groups';

/// The flag of `ResetGroupEncryption` (`FEATURE_GROUPS_RESET`): whether an
/// admin is offered to start a stopped group's encryption again. A device
/// follows a reset someone else made whatever this says.
const kFeatureGroupsReset = 'groups_reset';

/// The flag of the group outbox (`FEATURE_GROUPS_OUTBOX`): whether a message to
/// an encrypted group is stored on the device before it is sent, and shows at
/// once. Off, what was stored while it was on still goes out.
const kFeatureGroupsOutbox = 'groups_outbox';

/// The most people in one group, the creator included (the server's
/// `MaxGroupMembers`). Each needs a device in it, so no more than
/// [kMaxGroupDevices].
const kMaxGroupMembers = 20;

/// The most devices of all its people in one encrypted group (the server's
/// `MaxGroupDevices`). With the hybrid cipher suite a welcome carries about
/// 2.6 KB per device, and a device can process 64 KB: crypto/README.md, "The
/// hybrid cipher suite".
const kMaxGroupDevices = 20;

/// The `limit` of the server's LIMIT_REACHED for a group with
/// [kMaxGroupMembers] people or [kMaxGroupDevices] devices.
const kLimitGroupMembers = 'group_members';
const kLimitGroupDevices = 'group_devices';

/// The flag of larger groups (`FEATURE_GROUPS_LARGE`): whether this person may
/// make and grow a group to [kMaxLargeGroupMembers]. Being in one needs
/// nothing.
const kFeatureGroupsLarge = 'groups_large';

/// The most people in one group with [kFeatureGroupsLarge] on (the server's
/// `MaxLargeGroupMembers`): no more than without it, until larger groups fit
/// the hybrid cipher suite.
const kMaxLargeGroupMembers = kMaxGroupMembers;

/// The most characters in a group name (the server's rule).
const kMaxGroupNameLength = 64;
