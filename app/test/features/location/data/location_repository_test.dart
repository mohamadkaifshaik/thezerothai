import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/location/data/area_catalog_cache.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/location/v1/location.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/location/v1/location.pbenum.dart' as pbe;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_transport.dart';

pb.LocationSettings _settings({String? area, bool granted = false}) =>
    pb.LocationSettings(
      area: area == null
          ? null
          : pb.AreaSummary(
              areaId: area,
              name: 'Some Area',
              kind: pbe.AreaKind.AREA_KIND_AREA,
              cityId: 'in.x',
              cityName: 'Xcity',
            ),
      consent: granted
          ? pb.ConsentState(
              action: pbe.LocationConsentAction.LOCATION_CONSENT_ACTION_GRANTED,
              copyVersion: 1,
            )
          : null,
      requiredCopyVersion: 1,
      currentCopyVersion: 4,
    );

void main() {
  late FakeTransport transport;
  late List<Object> requests;
  late bool enabled;
  late SessionEpoch epoch;
  Object? fail;
  var listPages = <pb.ListAreasResponse>[];

  LocationRepository build({int pageSize = 2, AreaCatalogCache? cache}) =>
      LocationRepository(
        apiClient: ApiClient.withTransport(transport),
        gate: ServiceFeatureGate(isEnabled: () => enabled),
        epoch: epoch,
        pageSize: pageSize,
        catalogCache: cache,
      );

  setUp(() {
    enabled = true;
    fail = null;
    requests = [];
    epoch = SessionEpoch();
    listPages = [];
    transport = FakeTransport((procedure, input) async {
      requests.add(input);
      final error = fail;
      if (error != null) throw error;
      return switch (input) {
        pb.GetLocationSettingsRequest() => pb.GetLocationSettingsResponse(
          settings: _settings(area: 'in.x.one', granted: true),
        ),
        pb.SetAreaRequest r => pb.SetAreaResponse(
          settings: _settings(area: r.areaId, granted: true),
        ),
        pb.ClearAreaRequest() => pb.ClearAreaResponse(settings: _settings()),
        pb.ListAreasRequest() => listPages.removeAt(0),
        beacons.ListAreaPlanCountsRequest() =>
          beacons.ListAreaPlanCountsResponse(
            counts: [
              beacons.AreaPlanCount(
                areaId: 'in.x',
                count: beacons.NearbyCount(plans: 40),
              ),
              beacons.AreaPlanCount(
                areaId: 'in.x.one',
                count: beacons.NearbyCount(few: true),
              ),
            ],
          ),
        _ => throw StateError('unexpected $input'),
      };
    });
  });

  test(
    'planCounts: the plans of each area, "a few" without a number',
    () async {
      final counts = await build().planCounts();
      expect(counts.keys, ['in.x', 'in.x.one']);
      expect(counts['in.x'], const AreaPlans(plans: 40));
      expect(counts['in.x.one'], const AreaPlans.few());
    },
  );

  test('planCounts: nothing is sent with location off', () async {
    enabled = false;
    await expectLater(
      build().planCounts(),
      throwsA(isA<FeatureDisabledException>()),
    );
    expect(requests, isEmpty);
  });

  test(
    'a read that completes after withdrawal returns the cleared settings',
    () async {
      final slow = Completer<pb.GetLocationSettingsResponse>();
      transport = FakeTransport((procedure, input) async {
        if (input is pb.GetLocationSettingsRequest) return slow.future;
        return pb.ClearAreaResponse(settings: _settings());
      });
      final repo = build();
      final pending = repo.getSettings(refresh: true);
      final cleared = await repo.clearArea();
      slow.complete(
        pb.GetLocationSettingsResponse(
          settings: _settings(area: 'in.x.one', granted: true),
        ),
      );
      expect(await pending, same(cleared));
      expect((await repo.getSettings()).consentValid, isFalse);
    },
  );

  for (final switchAccount in [false, true]) {
    test('withdrawal follows grant, account switch = $switchAccount', () async {
      final slow = Completer<pb.SetAreaResponse>();
      final started = Completer<void>();
      transport = FakeTransport((procedure, input) async {
        requests.add(input);
        if (input is pb.SetAreaRequest) {
          started.complete();
          return slow.future;
        }
        return pb.ClearAreaResponse(settings: _settings());
      });
      final repo = build();
      final grant = repo.setArea('in.x.one');
      await started.future;
      final clear = repo.clearArea();
      if (switchAccount) epoch.end();
      await Future<void>.delayed(Duration.zero);
      expect(requests, hasLength(1));
      slow.complete(
        pb.SetAreaResponse(
          settings: _settings(area: 'in.x.one', granted: true),
        ),
      );
      expect((await grant).area?.id, switchAccount ? null : 'in.x.one');
      expect((await clear).area, isNull);
      expect(requests, hasLength(switchAccount ? 1 : 2));
      if (!switchAccount) {
        expect(requests.last, isA<pb.ClearAreaRequest>());
        expect((await repo.getSettings()).area, isNull);
      }
    });
  }

  test('getSettings maps the area and consent and is memoised', () async {
    final repo = build();
    final a = await repo.getSettings();
    final b = await repo.getSettings();
    expect(a.area?.id, 'in.x.one');
    expect(a.area?.label, 'Some Area, Xcity');
    expect(a.consentValid, isTrue);
    expect(a.currentCopyVersion, 4);
    expect(identical(a, b), isTrue);
    expect(requests, hasLength(1));
  });

  test('refresh and a new session epoch read again', () async {
    final repo = build();
    await repo.getSettings();
    await repo.getSettings(refresh: true);
    epoch.end();
    await repo.getSettings();
    expect(requests, hasLength(3));
  });

  test('a failed read is not remembered', () async {
    final repo = build();
    fail = connect.ConnectException(connect.Code.unavailable, 'down');
    await expectLater(repo.getSettings(), throwsA(isA<AppException>()));
    fail = null;
    await repo.getSettings();
    expect(requests, hasLength(2));
  });

  test('reads and clear bypass a closed gate; set does not', () async {
    enabled = false;
    final repo = build();
    await repo.getSettings();
    await repo.clearArea();
    expect(requests, hasLength(2));
    await expectLater(
      repo.setArea('in.x.one'),
      throwsA(isA<FeatureDisabledException>()),
    );
    await expectLater(repo.catalog(), throwsA(isA<FeatureDisabledException>()));
    expect(requests, hasLength(2));
  });

  test('setArea sends the consent and a fresh key, then publishes', () async {
    final repo = build();
    final seen = <LocationSettingsData>[];
    repo.changes.listen(seen.add);
    await repo.setArea(
      'in.x.one',
      consent: const ConsentGrantData(copyVersion: 1, adultConfirmed: true),
    );
    await repo.setArea('in.x.two');
    final first = requests[0] as pb.SetAreaRequest;
    final second = requests[1] as pb.SetAreaRequest;
    expect(first.consent.copyVersion, 1);
    expect(first.consent.adultConfirmed, isTrue);
    expect(second.hasConsent(), isFalse);
    expect(first.idempotencyKey, isNot(second.idempotencyKey));
    expect(first.idempotencyKey, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
    await Future<void>.delayed(Duration.zero);
    expect(seen, hasLength(2));
    // The memo now holds the stored answer: no extra read.
    expect((await repo.getSettings()).area?.id, 'in.x.two');
    expect(requests, hasLength(2));
  });

  test(
    'a failed write sent again reuses its key; a new one does not',
    () async {
      final repo = build();
      fail = connect.ConnectException(connect.Code.deadlineExceeded, 'slow');
      await expectLater(repo.setArea('in.x.one'), throwsA(isA<AppException>()));
      fail = null;
      await repo.setArea('in.x.one');
      await repo.setArea('in.x.one');
      final keys = [
        for (final r in requests.cast<pb.SetAreaRequest>()) r.idempotencyKey,
      ];
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));

      fail = connect.ConnectException(connect.Code.unavailable, 'down');
      await expectLater(repo.setArea('in.x.two'), throwsA(isA<AppException>()));
      fail = null;
      await repo.setArea('in.x.three');
      final set = requests.cast<pb.SetAreaRequest>();
      expect(set[4].idempotencyKey, isNot(set[3].idempotencyKey));

      fail = connect.ConnectException(connect.Code.unavailable, 'down');
      await expectLater(repo.clearArea(), throwsA(isA<AppException>()));
      fail = null;
      await repo.clearArea();
      final clears = requests.whereType<pb.ClearAreaRequest>().toList();
      expect(clears[1].idempotencyKey, clears[0].idempotencyKey);
    },
  );

  test('clearArea returns settings without an area', () async {
    final data = await build().clearArea();
    expect(data.area, isNull);
    expect(
      transportProcedure(transport),
      '/dzeroth.location.v1.LocationService/ClearArea',
    );
  });

  test('consent_required maps to a state conflict', () async {
    fail = connect.ConnectException(
      connect.Code.failedPrecondition,
      'consent',
      details: [
        connect.ErrorDetail(
          'type.googleapis.com/dzeroth.common.v1.ErrorDetail',
          common.ErrorDetail(metadata: {'reason': 'consent_required'}.entries)
              .writeToBuffer(),
        ),
      ],
    );
    await expectLater(
      build().setArea('in.x.one'),
      throwsA(
        isA<StateConflictException>().having(
          (e) => e.reason,
          'reason',
          'consent_required',
        ),
      ),
    );
  });

  test(
    'catalog pages to the end and keeps the cache on not_modified',
    () async {
      pb.Area area(String id) => pb.Area(
        areaId: id,
        name: id,
        kind: pbe.AreaKind.AREA_KIND_AREA,
        cityId: 'in.x',
        cityName: 'Xcity',
        aliases: ['al'],
      );
      listPages = [
        pb.ListAreasResponse(
          areas: [area('in.x.a'), area('in.x.b')],
          nextPageToken: 't',
          version: Int64(7),
        ),
        pb.ListAreasResponse(areas: [area('in.x.c')], version: Int64(7)),
      ];
      final repo = build();
      final first = await repo.catalog();
      expect(first.areas.map((a) => a.ref.id), ['in.x.a', 'in.x.b', 'in.x.c']);
      expect(first.version, 7);
      expect(first.areas.first.aliases, ['al']);
      expect((requests[1] as pb.ListAreasRequest).pageToken, 't');

      listPages = [pb.ListAreasResponse(notModified: true, version: Int64(7))];
      final second = await repo.catalog();
      expect(identical(first, second), isTrue);
      expect((requests.last as pb.ListAreasRequest).knownVersion, Int64(7));
    },
  );

  test('catalogue refuses cyclic cursors and version changes', () async {
    for (final version in [1, 2]) {
      listPages = [
        pb.ListAreasResponse(
          areas: [pb.Area(areaId: 'in.a')],
          version: Int64(1),
          nextPageToken: 'repeat',
        ),
        pb.ListAreasResponse(
          areas: [pb.Area(areaId: 'in.b')],
          version: Int64(version),
          nextPageToken: version == 1 ? 'repeat' : '',
        ),
      ];
      await expectLater(build().catalog(), throwsA(isA<UnknownApiException>()));
    }
  });

  group('device catalogue cache (audit P2-4)', () {
    pb.Area area(String id) => pb.Area(
      areaId: id,
      name: id,
      kind: pbe.AreaKind.AREA_KIND_CITY,
      cityId: id,
      cityName: id,
      aliases: ['al'],
    );

    test('a fresh catalogue is written, and after a restart it seeds '
        'known_version and survives not_modified', () async {
      final cache = _MemoryCache();
      listPages = [
        pb.ListAreasResponse(areas: [area('in.p')], version: Int64(3)),
      ];
      await build(cache: cache).catalog();
      await Future<void>.delayed(Duration.zero);
      expect(cache.value, isNotNull);

      listPages = [pb.ListAreasResponse(notModified: true, version: Int64(3))];
      final restarted = await build(cache: cache).catalog();
      expect((requests.last as pb.ListAreasRequest).knownVersion, Int64(3));
      expect(restarted.areas.single.ref.id, 'in.p');
      expect(restarted.areas.single.ref.type, AreaType.city);
      expect(restarted.areas.single.aliases, ['al']);
    });

    test('offline, the device catalogue answers', () async {
      final cache = _MemoryCache();
      listPages = [
        pb.ListAreasResponse(areas: [area('in.q')], version: Int64(4)),
      ];
      await build(cache: cache).catalog();
      await Future<void>.delayed(Duration.zero);

      fail = connect.ConnectException(connect.Code.unavailable, 'offline');
      final offline = await build(cache: cache).catalog();
      expect(offline.areas.single.ref.id, 'in.q');
    });

    test('offline with no device catalogue still fails; flag off never '
        'serves from the device', () async {
      fail = connect.ConnectException(connect.Code.unavailable, 'offline');
      await expectLater(
        build(cache: _MemoryCache()).catalog(),
        throwsA(isA<AppException>()),
      );
      fail = null;
      final cache = _MemoryCache()
        ..value = encodeAreaCatalog(
          const AreaCatalog(
            version: 1,
            areas: [
              AreaEntry(
                ref: AreaRef(
                  id: 'in.r',
                  name: 'R',
                  type: AreaType.city,
                  cityId: 'in.r',
                  cityName: 'R',
                ),
              ),
            ],
          ),
        );
      enabled = false;
      await expectLater(
        build(cache: cache).catalog(),
        throwsA(isA<FeatureDisabledException>()),
      );
    });

    test('a damaged device entry is ignored', () {
      expect(decodeAreaCatalog('{"version": 1'), isNull);
      expect(decodeAreaCatalog('{"version": 0, "areas": []}'), isNull);
      expect(decodeAreaCatalog(null), isNull);
    });
  });
}

String transportProcedure(FakeTransport t) => t.calledProcedures.last;

class _MemoryCache implements AreaCatalogCache {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String json) async => value = json;
}
