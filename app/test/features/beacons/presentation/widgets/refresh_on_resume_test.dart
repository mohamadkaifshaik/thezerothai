import 'package:dzeroth/features/beacons/presentation/widgets/shared/refresh_on_resume.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('refreshes on resume only once the list is stale (P2-1)', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 11, 20);
    var refreshes = 0;
    await tester.pumpWidget(
      RefreshOnResume(
        clock: () => now,
        onRefresh: () => refreshes++,
        child: const SizedBox(),
      ),
    );

    void cycle() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    now = now.add(const Duration(minutes: 2));
    cycle();
    expect(refreshes, 0, reason: 'fresh: nothing sent');

    now = now.add(const Duration(minutes: 4));
    cycle();
    expect(refreshes, 1);

    now = now.add(const Duration(minutes: 1));
    cycle();
    expect(refreshes, 1, reason: 'just refreshed');
  });
}
