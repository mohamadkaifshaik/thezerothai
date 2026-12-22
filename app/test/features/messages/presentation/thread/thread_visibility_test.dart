import 'package:dzeroth/features/messages/presentation/thread/thread_visibility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Thread extends StatefulWidget {
  const _Thread(this.told);

  final void Function(bool visible) told;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread>
    with WidgetsBindingObserver, ThreadVisibility {
  @override
  void onVisible(bool visible) => widget.told(visible);

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('seen while the app is in front and no page covers it', (
    tester,
  ) async {
    bool? visible;
    var told = 0;
    Future<void> pump({required bool covered}) => tester.pumpWidget(
      TickerMode(
        enabled: !covered,
        child: _Thread((v) {
          visible = v;
          told++;
        }),
      ),
    );
    void app(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);

    await pump(covered: false);
    expect(visible, isTrue);

    // A system sheet, or a window that lost the focus: still on the screen.
    app(AppLifecycleState.inactive);
    expect(visible, isTrue);
    app(AppLifecycleState.hidden);
    expect(visible, isFalse);
    app(AppLifecycleState.paused);
    expect(visible, isFalse);
    // On the way back it is not seen before `resumed`.
    app(AppLifecycleState.hidden);
    app(AppLifecycleState.inactive);
    expect(visible, isFalse);

    // Covered meanwhile: the app in front again is not enough.
    await pump(covered: true);
    app(AppLifecycleState.resumed);
    expect(visible, isFalse);
    await pump(covered: false);
    expect(visible, isTrue);

    await tester.pumpWidget(const SizedBox());
    told = 0;
    app(AppLifecycleState.inactive);
    app(AppLifecycleState.resumed);
    expect(told, 0);
  });
}
