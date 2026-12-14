/// Name of the account-lifecycle flag (data export; on older servers also
/// delete account) as exposed through `GetMeResponse.enabled_features`. A
/// missing name means off. Never hardcode `'account_lifecycle'` anywhere else.
const kFeatureAccountLifecycle = 'account_lifecycle';

/// Name the server adds to `GetMeResponse.enabled_features` whenever it
/// accepts DeleteAccount, whatever the lifecycle flag says: deleting one's
/// own account is always offered. Not a flag (no rollout); older servers
/// never send it and still gate deletion behind [kFeatureAccountLifecycle].
const kFeatureAccountDelete = 'account_delete';

/// Whether Delete account is offered for this flag set: the always-on
/// [kFeatureAccountDelete], or [kFeatureAccountLifecycle] from an older server.
bool accountDeleteOffered(Set<String> enabledFeatures) =>
    enabledFeatures.contains(kFeatureAccountDelete) ||
    enabledFeatures.contains(kFeatureAccountLifecycle);

/// Name of the flag that offers the data export as one ZIP archive
/// (`export_zip`). Off means the JSON object only.
const kFeatureExportZip = 'export_zip';
