/// Name of the group chats flag in `GetMeResponse.enabled_features`
/// (`FEATURE_GROUPS`) and the `metadata["feature"]` of its FEATURE_DISABLED
/// answer. Never hardcode `'groups'` anywhere else.
const kFeatureGroups = 'groups';

/// The most people in one group, the creator included (the server's
/// `MaxGroupMembers`).
const kMaxGroupMembers = 32;

/// The most characters in a group name (the server's rule).
const kMaxGroupNameLength = 64;
