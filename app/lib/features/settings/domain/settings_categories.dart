/// The Settings categories, the same at every size.
///
/// The URL is the source of truth: `/settings` is the list of categories (or,
/// beside the list, the placeholder), and the open category is the `c` query
/// parameter (`/settings?c=account`), so no route is added (ADR-0034 section
/// 6). A leaf page (`/settings/<leaf>`) belongs to the category of
/// [settingsCategoryOfLeaf].
///
/// Only the categories whose rows exist are listed. Notifications (F6, the
/// push switches) shows with `notifications` and `notification_prefs` on.
enum SettingsCategory {
  account('account', 'Your account'),
  privacy('privacy', 'Privacy and safety'),
  notifications('notifications', 'Notifications'),
  display('display', 'Display and data'),
  about('about', 'About and support');

  const SettingsCategory(this.id, this.label);

  /// The value of the `c` query parameter.
  final String id;

  /// The row title in the categories list and the category page's title.
  final String label;
}

/// The name of the query parameter that selects a category.
const kSettingsCategoryParam = 'c';

/// The category whose [SettingsCategory.id] is [id]; null for a missing or
/// unknown value (the fallback: the list in band A, the placeholder in B).
SettingsCategory? settingsCategoryFromId(String? id) {
  if (id == null) return null;
  for (final category in SettingsCategory.values) {
    if (category.id == id) return category;
  }
  return null;
}

/// The location of [category]'s page: `/settings?c=<id>`.
String settingsCategoryLocation(SettingsCategory category) =>
    '/settings?$kSettingsCategoryParam=${category.id}';

/// The category a Settings leaf page belongs to (its "up" target and the
/// selection of the categories list while it is open); null for any other
/// path.
SettingsCategory? settingsCategoryOfLeaf(String path) => switch (path) {
  '/settings/profile' ||
  '/settings/handle' ||
  '/settings/sign-in-methods' ||
  '/settings/export' ||
  '/settings/delete-account' => SettingsCategory.account,
  '/settings/blocked' ||
  '/settings/muted' ||
  '/settings/messages' ||
  '/settings/encryption' ||
  '/settings/encryption/reset' ||
  '/settings/encryption/about' ||
  '/settings/location' ||
  '/settings/location/consent' => SettingsCategory.privacy,
  '/settings/notifications' => SettingsCategory.notifications,
  '/settings/data-usage' => SettingsCategory.display,
  '/settings/account-status' => SettingsCategory.about,
  _ => null,
};

/// The category the categories list marks for the shell [uri]: the `c` of
/// `/settings`, or the category of a leaf page. Whether that category has
/// visible rows is the list's own check.
SettingsCategory? settingsCategoryForUri(Uri uri) {
  if (uri.path == '/settings') {
    return settingsCategoryFromId(uri.queryParameters[kSettingsCategoryParam]);
  }
  return settingsCategoryOfLeaf(uri.path);
}
