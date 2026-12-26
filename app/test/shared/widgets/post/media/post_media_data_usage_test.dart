import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/features/settings/domain/data_usage.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/rigs/theme_harness.dart';

/// Settings > Data usage in the feed: which URL a photo loads under each
/// combination of Data saver, High-quality images and the connection.

class _MemoryStore implements DataUsageStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

common.MediaRef _ref(int w, int h) => common.MediaRef(
  url: 'https://cdn/full.jpg',
  thumbUrl: 'https://cdn/t.jpg',
  width: w,
  height: h,
  contentType: 'image/jpeg',
);

/// A legacy photo at 3x: its 400 px thumbnail is too small for the frame.
final _legacy = _ref(1600, 1200);

Future<void> _pump(
  WidgetTester tester,
  common.MediaRef ref, {
  DataUsageCubit? cubit,
  bool useFullImage = false,
}) async {
  addTearDown(() => tester.takeException());
  Widget media = Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(devicePixelRatio: 3),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 306,
          child: PostMedia(media: [ref], useFullImage: useFullImage),
        ),
      ),
    ),
  );
  if (cubit != null) {
    media = BlocProvider.value(value: cubit, child: media);
  }
  await pumpThemed(tester, media, size: const Size(390, 900));
}

String _firstUrl(WidgetTester tester) => tester
    .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
    .first
    .imageUrl;

DataUsageCubit _cubit({
  bool dataSaver = false,
  DataUse images = DataUse.always,
  bool metered = false,
}) {
  final cubit = DataUsageCubit(
    _MemoryStore(),
    FakeNetworkTypeService(metered: metered),
  );
  addTearDown(cubit.close);
  if (dataSaver) cubit.setDataSaver(true);
  cubit.setImages(images);
  return cubit;
}

void main() {
  testWidgets('without the cubit a legacy photo still loads the full file', (
    tester,
  ) async {
    await _pump(tester, _legacy);
    expect(_firstUrl(tester), 'https://cdn/full.jpg');
  });

  testWidgets('defaults: a legacy photo loads the full file', (tester) async {
    await _pump(tester, _legacy, cubit: _cubit());
    expect(_firstUrl(tester), 'https://cdn/full.jpg');
  });

  testWidgets('data saver keeps even an old small thumb on mobile data', (
    tester,
  ) async {
    await _pump(tester, _legacy, cubit: _cubit(dataSaver: true, metered: true));
    expect(_firstUrl(tester), 'https://cdn/t.jpg');
  });

  testWidgets('Never keeps the thumbnail', (tester) async {
    await _pump(tester, _legacy, cubit: _cubit(images: DataUse.never));
    expect(_firstUrl(tester), 'https://cdn/t.jpg');
  });

  testWidgets('On Wi-Fi: full on Wi-Fi, thumbnail on mobile data', (
    tester,
  ) async {
    await _pump(tester, _legacy, cubit: _cubit(images: DataUse.onWifi));
    expect(_firstUrl(tester), 'https://cdn/full.jpg');
    await _pump(
      tester,
      _legacy,
      cubit: _cubit(images: DataUse.onWifi, metered: true),
    );
    expect(_firstUrl(tester), 'https://cdn/t.jpg');
  });

  testWidgets('a change of connection updates a visible photo', (tester) async {
    final network = FakeNetworkTypeService();
    final cubit = DataUsageCubit(_MemoryStore(), network);
    addTearDown(cubit.close);
    await cubit.setImages(DataUse.onWifi);
    await _pump(tester, _legacy, cubit: cubit);
    expect(_firstUrl(tester), 'https://cdn/full.jpg');
    network.setMetered(true);
    await tester.pump(); // the cubit's stream delivers
    await tester.pump();
    expect(_firstUrl(tester), 'https://cdn/t.jpg');
    expect(cubit.state.metered, isTrue);
  });

  testWidgets('the detail view loads the full image whatever the choice', (
    tester,
  ) async {
    await _pump(
      tester,
      _ref(2048, 1536),
      cubit: _cubit(dataSaver: true, metered: true),
      useFullImage: true,
    );
    expect(_firstUrl(tester), 'https://cdn/full.jpg');
  });
}
