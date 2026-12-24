import 'package:dzeroth/features/media/domain/image_size_plan.dart';
import 'package:dzeroth/features/settings/domain/data_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_network_type_service.dart';

class _Store implements DataUsageStore {
  _Store([Map<String, String>? values]) : values = values ?? {};

  final Map<String, String> values;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('read');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('write');
    values[key] = value;
  }
}

void main() {
  test('defaults: everything on, nothing saved', () async {
    final cubit = DataUsageCubit(_Store(), FakeNetworkTypeService());
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state.dataSaver, isFalse);
    expect(cubit.state.images, DataUse.always);
    expect(cubit.state.uploads, DataUse.always);
    expect(cubit.state.loaded, isTrue);
  });

  test('choices are saved and loaded by a new cubit', () async {
    final store = _Store();
    final first = DataUsageCubit(store, FakeNetworkTypeService());
    await first.setDataSaver(true);
    await first.setImages(DataUse.onWifi);
    await first.setUploads(DataUse.onWifi);
    await first.close();
    expect(store.values, {
      'data_saver': 'true',
      'high_quality_images': 'wifi_only',
      'high_quality_uploads': 'wifi_only',
    });

    final second = DataUsageCubit(store, FakeNetworkTypeService());
    addTearDown(second.close);
    await second.load();
    expect(second.state.dataSaver, isTrue);
    expect(second.state.images, DataUse.onWifi);
    expect(second.state.uploads, DataUse.onWifi);
  });

  test('an unknown saved value falls back to the default', () async {
    final cubit = DataUsageCubit(
      _Store({'high_quality_images': 'bogus'}),
      FakeNetworkTypeService(),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state.images, DataUse.always);
  });

  test('a broken disk never breaks the choice for the session', () async {
    final store = _Store()
      ..failReads = true
      ..failWrites = true;
    final cubit = DataUsageCubit(store, FakeNetworkTypeService());
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state.loaded, isTrue);
    await cubit.setDataSaver(true);
    expect(cubit.state.dataSaver, isTrue);
  });

  test('follows the connection type', () async {
    final network = FakeNetworkTypeService();
    final cubit = DataUsageCubit(_Store(), network);
    addTearDown(cubit.close);
    expect(cubit.state.metered, isFalse);
    network.setMetered(true);
    expect(cubit.state.metered, isTrue);
  });

  group('upload plan selection', () {
    test('the cubit state answers at processing time', () async {
      final network = FakeNetworkTypeService();
      final cubit = DataUsageCubit(_Store(), network);
      addTearDown(cubit.close);
      await cubit.setUploads(DataUse.onWifi);
      expect(cubit.state.uploadQuality, ImageQuality.high);
      network.setMetered(true);
      expect(cubit.state.uploadQuality, ImageQuality.standard);

      await cubit.setUploads(DataUse.never);
      network.setMetered(false);
      expect(cubit.state.uploadQuality, ImageQuality.standard);
    });
  });

  group('autoplay', () {
    test('defaults to Mobile data & Wi-Fi and is saved and loaded', () async {
      final store = _Store();
      final first = DataUsageCubit(store, FakeNetworkTypeService());
      await first.load();
      expect(first.state.autoplay, DataUse.always);
      expect(first.state.mayAutoplay, isTrue);
      await first.setAutoplay(DataUse.never);
      await first.close();
      expect(store.values['autoplay_media'], 'never');

      final second = DataUsageCubit(store, FakeNetworkTypeService());
      addTearDown(second.close);
      await second.load();
      expect(second.state.autoplay, DataUse.never);
      expect(second.state.mayAutoplay, isFalse);
    });

    test('an unknown stored value is Always; the old "smaller" is Never', () {
      expect(DataUse.fromId('bogus'), DataUse.always);
      expect(DataUse.fromId(null), DataUse.always);
      expect(DataUse.fromId('smaller'), DataUse.never);
      for (final v in DataUse.values) {
        expect(DataUse.fromId(v.id), v);
      }
    });
  });

  group('when each choice holds', () {
    for (final (choice, wifi, mobile) in const [
      (DataUse.always, true, true),
      (DataUse.onWifi, true, false),
      (DataUse.never, false, false),
    ]) {
      for (final saver in [false, true]) {
        test('${choice.label}, data saver ${saver ? 'on' : 'off'}', () async {
          final network = FakeNetworkTypeService();
          final cubit = DataUsageCubit(_Store(), network);
          addTearDown(cubit.close);
          await cubit.setDataSaver(saver);
          await cubit.setImages(choice);
          await cubit.setUploads(choice);
          await cubit.setAutoplay(choice);
          void expectAll(bool allowed) {
            expect(cubit.state.feedMayLoadFull, allowed);
            expect(cubit.state.mayAutoplay, allowed);
            expect(
              cubit.state.uploadQuality,
              allowed ? ImageQuality.high : ImageQuality.standard,
            );
          }

          expectAll(wifi);
          network.setMetered(true);
          // Data saver turns Always into On Wi-Fi.
          expectAll(mobile && !saver);
        });
      }
    }

    test('where the connection is not known, Data saver counts it as mobile '
        'data', () async {
      final cubit = DataUsageCubit(
        _Store(),
        FakeNetworkTypeService(canDistinguish: false),
      );
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.feedMayLoadFull, isTrue);
      await cubit.setDataSaver(true);
      expect(cubit.state.feedMayLoadFull, isFalse);
      expect(cubit.state.mayAutoplay, isFalse);
    });
  });
}
