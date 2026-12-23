import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:uuid/uuid.dart';

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/session_epoch.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../gen/dzeroth/location/v1/location.pb.dart' as pb;
import '../../../gen/dzeroth/location/v1/location.pbenum.dart' as pbe;
import '../domain/location_models.dart';
import 'area_catalog_cache.dart';

/// The caller's chosen area and its consent, over `LocationService`.
///
/// - [getSettings] and [clearArea] bypass the service gate on purpose: a user
///   can always see and withdraw a stored area, in every flag mode.
/// - [setArea] and [catalog] go through the `location` gate (0 RPCs while the
///   flag is off).
/// - The settings read is memoised for the session (dropped by a successful
///   set or clear and when the [SessionEpoch] ends) and every change is also
///   published on [changes], so open screens agree.
/// - Each set and clear sends a fresh idempotency key, except that sending
///   the same request again after it failed reuses that request's key, so a
///   write whose answer was lost is replayed by the server, not applied twice.
class LocationRepository {
  LocationRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
    required SessionEpoch epoch,
    Uuid? uuid,
    this.pageSize = 500,
    AreaCatalogCache? catalogCache,
  }) : _catalogCache = catalogCache,
       _apiClient = apiClient,
       _gate = gate,
       _epoch = epoch,
       _uuid = uuid ?? const Uuid(),
       _seenEpoch = epoch.value;

  final ApiClient _apiClient;
  final ServiceFeatureGate _gate;
  final SessionEpoch _epoch;
  final Uuid _uuid;
  final AreaCatalogCache? _catalogCache;
  bool _cacheRead = false;

  /// ListAreas page size (the server clamps it at 500).
  final int pageSize;

  final _changes = StreamController<LocationSettingsData>.broadcast();
  Future<LocationSettingsData>? _memo;
  LocationSettingsData? _lastWrite;
  Future<void>? _writeTail;
  AreaCatalog? _catalog;
  int _seenEpoch;

  /// The key and body of the last set or clear that did not succeed.
  String? _retryKey;
  String? _retryBody;

  /// Whether the `location` flag lets SetArea and ListAreas go out.
  bool get enabled => _gate.enabled;

  /// The settings after each successful set or clear.
  Stream<LocationSettingsData> get changes => _changes.stream;

  void _sync() {
    if (_epoch.value == _seenEpoch) return;
    _seenEpoch = _epoch.value;
    _pendingCatalog = null;
    _writeTail = null;
    _lastWrite = null;
    _memo = null;
    _retryKey = null;
    _retryBody = null;
  }

  /// The idempotency key for the request [body]: the failed request's key
  /// when [body] is that request again, else a fresh one.
  String _keyFor(String body) {
    final key = _retryBody == body ? _retryKey : null;
    if (key != null) return key;
    _retryBody = body;
    return _retryKey = _uuid.v4();
  }

  // Keep a withdrawal behind an earlier grant, even if two screens submit
  // simultaneously. An account switch discards work that has not yet started.
  Future<LocationSettingsData> _write(
    Future<pb.LocationSettings> Function() send,
  ) async {
    _sync();
    final epoch = _seenEpoch;
    final previous = _writeTail;
    final done = Completer<void>();
    _writeTail = done.future;
    try {
      if (previous != null) await previous;
      if (!_epoch.allows(epoch)) return const LocationSettingsData();
      final settings = await send();
      if (!_epoch.allows(epoch)) return const LocationSettingsData();
      _retryKey = null;
      _retryBody = null;
      final data = _lastWrite = _map(settings);
      _memo = Future.value(data);
      if (!_changes.isClosed) _changes.add(data);
      return data;
    } finally {
      if (identical(_writeTail, done.future)) _writeTail = null;
      done.complete();
    }
  }

  /// The caller's settings; one read per session unless [refresh].
  Future<LocationSettingsData> getSettings({bool refresh = false}) {
    _sync();
    if (refresh) _memo = null;
    final started = _memo ??= _readCurrent(_seenEpoch, _lastWrite);
    // A failure is not remembered.
    started.catchError((Object _) {
      if (identical(_memo, started)) _memo = null;
      return const LocationSettingsData();
    });
    return started;
  }

  // An in-flight reader also observes a later write, even before delivery
  // of the changes stream. Never forward settings across sessions.
  Future<LocationSettingsData> _readCurrent(
    int epoch,
    LocationSettingsData? before,
  ) async {
    try {
      final data = await _read();
      if (epoch != _epoch.value) return const LocationSettingsData();
      return identical(before, _lastWrite) ? data : _lastWrite!;
    } catch (_) {
      if (epoch != _epoch.value) return const LocationSettingsData();
      if (!identical(before, _lastWrite)) return _lastWrite!;
      rethrow;
    }
  }

  Future<LocationSettingsData> _read() => guardApiCall(() async {
    final response = await _apiClient.location.getLocationSettings(
      pb.GetLocationSettingsRequest(),
    );
    return _map(response.settings);
  });

  /// Stores [areaId]; [consent] is required unless the stored consent covers
  /// the current text (the server answers `consent_required` otherwise).
  Future<LocationSettingsData> setArea(
    String areaId, {
    ConsentGrantData? consent,
  }) => _write(() async {
    final key = _keyFor(
      'set|$areaId|${consent?.copyVersion}|${consent?.adultConfirmed}',
    );
    final response = await _gate.run(
      () => _apiClient.location.setArea(
        pb.SetAreaRequest(
          idempotencyKey: key,
          areaId: areaId,
          consent: consent == null
              ? null
              : pb.ConsentGrant(
                  copyVersion: consent.copyVersion,
                  adultConfirmed: consent.adultConfirmed,
                ),
        ),
      ),
    );
    return response.settings;
  });

  /// Withdraws: deletes the area and logs the withdrawal.
  Future<LocationSettingsData> clearArea() => _write(() async {
    final key = _keyFor('clear');
    final response = await guardApiCall(
      () => _apiClient.location.clearArea(
        pb.ClearAreaRequest(idempotencyKey: key),
      ),
    );
    return response.settings;
  });

  Future<AreaCatalog>? _pendingCatalog;

  /// The whole catalogue, paged to the end; cached by `version` (a
  /// `not_modified` answer keeps the cache). The last catalogue is also kept
  /// on the device when a [AreaCatalogCache] is given: it seeds
  /// `known_version` after a restart and answers when the network fails
  /// (the picker works offline).
  Future<AreaCatalog> catalog() {
    _sync();
    final pending = _pendingCatalog;
    if (pending != null) return pending;
    final epoch = _epoch.value;
    return _pendingCatalog = _loadCatalog().whenComplete(() {
      if (epoch == _epoch.value) _pendingCatalog = null;
    });
  }

  /// How many public plans each area has, by area id; one without plans is
  /// left out. Up to ten minutes old, and the same for everyone.
  Future<Map<String, AreaPlans>> planCounts() async {
    final response = await _gate.run(
      () => _apiClient.beacons.listAreaPlanCounts(
        beacons.ListAreaPlanCountsRequest(),
      ),
    );
    return {
      for (final c in response.counts)
        c.areaId: c.count.few
            ? const AreaPlans.few()
            : AreaPlans(plans: c.count.plans),
    };
  }

  Future<AreaCatalog> _loadCatalog() async {
    await _readCatalogCache();
    final cached = _catalog;
    try {
      return await _fetchCatalog(cached);
    } on FeatureDisabledException {
      rethrow; // location off: never served from the device either
    } on AppException {
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<void> _readCatalogCache() async {
    final cache = _catalogCache;
    if (_cacheRead || cache == null) return;
    _cacheRead = true;
    try {
      _catalog ??= decodeAreaCatalog(await cache.read());
    } on Object {
      // A device cache that cannot be read is no cache.
    }
  }

  Future<AreaCatalog> _fetchCatalog(AreaCatalog? cached) async {
    final areas = <AreaEntry>[];
    final visited = <String>{};
    final ids = <String>{};
    const invalid = UnknownApiException('Could not refresh places. Try again.');
    var token = '';
    var version = 0;
    do {
      final response = await _gate.run(
        () => _apiClient.location.listAreas(
          pb.ListAreasRequest(
            limit: pageSize,
            pageToken: token,
            knownVersion: token.isEmpty && cached != null
                ? Int64(cached.version)
                : null,
          ),
        ),
      );
      final pageVersion = response.version.toInt();
      if (response.notModified) {
        if (token.isNotEmpty ||
            cached == null ||
            cached.version != pageVersion) {
          throw invalid;
        }
        return cached;
      }
      if (pageVersion <= 0 ||
          (token.isNotEmpty && version != pageVersion) ||
          areas.length + response.areas.length > 800 ||
          (response.areas.isEmpty && response.nextPageToken.isNotEmpty) ||
          response.areas.any(
            (area) => area.areaId.isEmpty || !ids.add(area.areaId),
          ) ||
          !visited.add(response.nextPageToken)) {
        throw invalid;
      }
      version = pageVersion;
      areas.addAll(response.areas.map(_entry));
      token = response.nextPageToken;
    } while (token.isNotEmpty);
    final fresh = _catalog = AreaCatalog(version: version, areas: areas);
    final cache = _catalogCache;
    if (cache != null) {
      unawaited(
        cache.write(encodeAreaCatalog(fresh)).catchError((Object _) {}),
      );
    }
    return fresh;
  }

  void dispose() => _changes.close();
}

AreaType _type(pbe.AreaKind kind) =>
    kind == pbe.AreaKind.AREA_KIND_CITY ? AreaType.city : AreaType.area;

AreaRef _ref(
  String id,
  String name,
  pbe.AreaKind kind,
  String cityId,
  String cityName,
) => AreaRef(
  id: id,
  name: name,
  type: _type(kind),
  cityId: cityId,
  cityName: cityName,
);

AreaEntry _entry(pb.Area a) => AreaEntry(
  ref: _ref(a.areaId, a.name, a.kind, a.cityId, a.cityName),
  aliases: List.of(a.aliases),
  retired: a.retired,
);

LocationSettingsData _map(pb.LocationSettings s) {
  final consent = s.hasConsent()
      ? ConsentInfo(
          granted:
              s.consent.action ==
              pbe.LocationConsentAction.LOCATION_CONSENT_ACTION_GRANTED,
          copyVersion: s.consent.copyVersion,
          at: s.consent.hasAt() ? s.consent.at.toDateTime() : null,
        )
      : null;
  return LocationSettingsData(
    area: s.hasArea() && s.area.areaId.isNotEmpty
        ? _ref(
            s.area.areaId,
            s.area.name,
            s.area.kind,
            s.area.cityId,
            s.area.cityName,
          )
        : null,
    consent: consent,
    requiredCopyVersion: s.requiredCopyVersion,
    currentCopyVersion: s.currentCopyVersion,
  );
}
