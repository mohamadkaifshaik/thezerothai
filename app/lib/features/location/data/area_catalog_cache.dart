import 'dart:convert';

import '../../../core/storage/app_database.dart';
import '../domain/location_models.dart';

/// Where the last area catalogue is kept on the device (audit P2-4), so the
/// picker works offline and a later open sends `known_version` (a
/// `not_modified` answer costs no catalogue bytes). The catalogue is public
/// and the same for every account: a device setting, not an account one.
abstract interface class AreaCatalogCache {
  Future<String?> read();
  Future<void> write(String json);
}

/// The drift device-settings table.
class DatabaseAreaCatalogCache implements AreaCatalogCache {
  DatabaseAreaCatalogCache(this._database);

  static const key = 'location:areaCatalog';

  final AppDatabase _database;

  @override
  Future<String?> read() => _database.readSetting(key);

  @override
  Future<void> write(String json) => _database.writeSetting(key, json);
}

/// The JSON a cache holds for [catalog].
String encodeAreaCatalog(AreaCatalog catalog) => jsonEncode({
  'version': catalog.version,
  'areas': [
    for (final a in catalog.areas)
      {
        'id': a.ref.id,
        'name': a.ref.name,
        'city': a.ref.type == AreaType.city,
        'cityId': a.ref.cityId,
        'cityName': a.ref.cityName,
        'aliases': a.aliases,
        'retired': a.retired,
      },
  ],
});

/// The catalogue in [json], or null when it does not parse (a damaged or
/// older entry is ignored, never an error).
AreaCatalog? decodeAreaCatalog(String? json) {
  if (json == null || json.isEmpty) return null;
  try {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final areas = [
      for (final a in m['areas'] as List<dynamic>)
        AreaEntry(
          ref: AreaRef(
            id: a['id'] as String,
            name: a['name'] as String,
            type: (a['city'] as bool) ? AreaType.city : AreaType.area,
            cityId: a['cityId'] as String,
            cityName: a['cityName'] as String,
          ),
          aliases: [for (final s in a['aliases'] as List<dynamic>) s as String],
          retired: a['retired'] as bool,
        ),
    ];
    final version = m['version'] as int;
    if (version <= 0 || areas.isEmpty) return null;
    return AreaCatalog(version: version, areas: areas);
  } on Object {
    return null;
  }
}
