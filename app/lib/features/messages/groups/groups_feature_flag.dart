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
/// `MaxGroupMembers`).
const kMaxGroupMembers = 32;

/// The flag of larger groups (`FEATURE_GROUPS_LARGE`): whether this person may
/// make and grow a group to [kMaxLargeGroupMembers]. Being in one needs
/// nothing.
const kFeatureGroupsLarge = 'groups_large';

/// The most people in one group with [kFeatureGroupsLarge] on (the server's
/// `MaxLargeGroupMembers`).
const kMaxLargeGroupMembers = 64;

/// The most characters in a group name (the server's rule).
const kMaxGroupNameLength = 64;
