import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/mobile_data_warning_sheet.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_network_type_service.dart';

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
  Future<({DataUsageCubit cubit, FakeNetworkTypeService network})> pumpSheet(
    WidgetTester tester, {
    bool metered = false,
    bool online = true,
    bool canDistinguish = true,
    bool dataSaver = false,
    VoidCallback? onOpenDataUsage,
  }) async {
    final network = FakeNetworkTypeService(
      metered: metered,
      online: online,
      canDistinguish: canDistinguish,
    );
    final cubit = DataUsageCubit(
      _MemoryDataUsageStore({
        if (dataSaver) DataUsageCubit.dataSaverKey: 'true',
      }),
      network,
    );
    addTearDown(() async {
      await cubit.close();
      network.dispose();
    });
    await cubit.load();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<DataUsageCubit>.value(
          value: cubit,
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const SizedBox.expand(),
                MobileDataWarningSheet(
                  network: network,
                  onOpenDataUsage: onOpenDataUsage ?? () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (cubit: cubit, network: network);
  }

  testWidgets('hidden on Wi-Fi and appears when switching to mobile data', (
    tester,
  ) async {
    final env = await pumpSheet(tester, metered: false);
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsNothing,
    );

    env.network.setMetered(true);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsOneWidget,
    );
    expect(find.text('Using mobile data'), findsOneWidget);
  });

  testWidgets('dismisses on Got it and reappears after Wi-Fi -> mobile data', (
    tester,
  ) async {
    final env = await pumpSheet(tester, metered: true);
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsOneWidget,
    );

    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsNothing,
    );

    env.network.setMetered(false);
    await tester.pumpAndSettle();
    env.network.setMetered(true);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsOneWidget,
    );
  });

  testWidgets('Data settings button invokes callback and dismisses', (
    tester,
  ) async {
    var opened = false;
    await pumpSheet(
      tester,
      metered: true,
      onOpenDataUsage: () => opened = true,
    );

    await tester.tap(find.text('Data settings'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsNothing,
    );
  });

  testWidgets('hidden when Data saver is enabled', (tester) async {
    await pumpSheet(tester, metered: true, dataSaver: true);
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsNothing,
    );
  });

  testWidgets('hidden when offline or platform cannot distinguish network', (
    tester,
  ) async {
    await pumpSheet(tester, metered: true, online: false);
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsNothing,
    );

    await pumpSheet(tester, metered: true, canDistinguish: false);
    expect(
      find.byKey(const ValueKey('mobile-data-warning-sheet')),
      findsNothing,
    );
  });
}
