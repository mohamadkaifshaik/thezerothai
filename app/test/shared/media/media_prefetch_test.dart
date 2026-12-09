import 'package:dzeroth/core/widgets/scroll/scroll_prefetch_listener.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart'
    show kVideoContentType;
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/media/media_prefetch.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes/fake_network_type_service.dart';

class _MemoryDataUsageStore implements DataUsageStore {
  _MemoryDataUsageStore([Map<String, String>? initial])
    : _values = {...?initial};

  final Map<String, String> _values;

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }
}

void main() {
  setUp(() {
    resetPrefetchedMediaCache();
    debugOnPrefetchImage = null;
  });

  tearDown(() {
    resetPrefetchedMediaCache();
    debugOnPrefetchImage = null;
  });

  group('media_prefetch', () {
    testWidgets(
      'prefetches media on both Wi-Fi and mobile data and deduplicates',
      (tester) async {
        final prefetched = <String>[];
        debugOnPrefetchImage = (url, _) => prefetched.add(url);

        final network = FakeNetworkTypeService(metered: true);
        final cubit = DataUsageCubit(_MemoryDataUsageStore(), network);
        addTearDown(() async {
          await cubit.close();
          network.dispose();
        });
        await cubit.load();

        late BuildContext captured;
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<DataUsageCubit>.value(
              value: cubit,
              child: Builder(
                builder: (context) {
                  captured = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        final photo = common.MediaRef(
          url: 'https://cdn.example/m/1234567890123456789.jpg?sig=a',
          thumbUrl: 'https://cdn.example/m/1234567890123456789_t.jpg?sig=a',
          contentType: 'image/jpeg',
        );
        prefetchMediaRef(captured, photo, includeFull: true);
        // Rotated signature for the same immutable object is deduplicated.
        prefetchMediaRef(
          captured,
          common.MediaRef(
            url: 'https://cdn.example/m/1234567890123456789.jpg?sig=b',
            thumbUrl: 'https://cdn.example/m/1234567890123456789_t.jpg?sig=b',
            contentType: 'image/jpeg',
          ),
          includeFull: true,
        );

        expect(prefetched, [
          'https://cdn.example/m/1234567890123456789_t.jpg?sig=a',
          'https://cdn.example/m/1234567890123456789.jpg?sig=a',
        ]);
      },
    );

    testWidgets('skips sensitive videos and respects Data saver', (
      tester,
    ) async {
      final prefetched = <String>[];
      debugOnPrefetchImage = (url, _) => prefetched.add(url);

      final network = FakeNetworkTypeService(metered: false);
      final cubit = DataUsageCubit(_MemoryDataUsageStore(), network);
      addTearDown(() async {
        await cubit.close();
        network.dispose();
      });
      await cubit.load();

      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<DataUsageCubit>.value(
            value: cubit,
            child: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      // Sensitive video (label bit 2) is never prefetched.
      prefetchMediaRef(
        captured,
        common.MediaRef(
          url: 'https://cdn.example/video.mp4',
          thumbUrl: 'https://cdn.example/video_t.jpg',
          contentType: kVideoContentType,
          videoLabels: 2,
        ),
      );
      expect(prefetched, isEmpty);

      // Turning on Data saver suppresses prefetching.
      await cubit.setDataSaver(true);
      await tester.pump();
      prefetchMediaRef(
        captured,
        common.MediaRef(
          url: 'https://cdn.example/photo.jpg',
          thumbUrl: 'https://cdn.example/photo_t.jpg',
          contentType: 'image/jpeg',
        ),
        includeFull: true,
      );
      expect(prefetched, isEmpty);
    });
  });

  group('ScrollPrefetchListener', () {
    testWidgets('triggers onPrefetch once scroll crosses 70% extent', (
      tester,
    ) async {
      var calls = 0;
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScrollPrefetchListener(
              enabled: true,
              onPrefetch: () => calls++,
              child: ListView.builder(
                controller: controller,
                itemCount: 40,
                itemExtent: 100,
                itemBuilder: (_, i) => Text('Item $i'),
              ),
            ),
          ),
        ),
      );

      final max = controller.position.maxScrollExtent;
      controller.jumpTo(max * 0.5);
      await tester.pump();
      expect(calls, 0);

      controller.jumpTo(max * 0.75);
      await tester.pump();
      expect(calls, greaterThanOrEqualTo(1));
    });
  });
}
