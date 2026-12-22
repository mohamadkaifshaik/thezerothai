import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keys that work anywhere on a page, wherever the focus is or when nothing
/// has it: `Shortcuts` alone needs a focused child. [onKey] answers whether it
/// took the key. Not while another page or a dialog is on top.
class PageKeys extends StatefulWidget {
  const PageKeys({super.key, required this.onKey, required this.child});

  final bool Function(KeyEvent event) onKey;
  final Widget child;

  @override
  State<PageKeys> createState() => _PageKeysState();
}

class _PageKeysState extends State<PageKeys> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool _handle(KeyEvent event) =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      widget.onKey(event);

  @override
  Widget build(BuildContext context) => widget.child;
}
