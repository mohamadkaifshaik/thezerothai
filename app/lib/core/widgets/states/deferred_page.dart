import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../network/app_exception.dart';
import '../../platform/page_reload.dart';
import 'app_error_view.dart';

/// A library that the web app loads when it is first needed (a `deferred`
/// import), so that few people's pages are not in everybody's first download.
/// On the other platforms it is part of the app and there at once.
///
/// One per import, kept in a top-level final: what is loaded stays loaded.
class DeferredLibrary {
  DeferredLibrary(this._load);

  final Future<void> Function() _load;
  Future<void>? _loading;
  bool _loaded = false;

  bool get isLoaded => _loaded;

  /// Loads it ahead of need; whoever then needs it says when that failed.
  void prepare() => unawaited(load().catchError((Object _) {}));

  /// Loads it once; a load that failed is tried again by the next call.
  Future<void> load() => _loading ??= _load().then(
    (_) => _loaded = true,
    onError: (Object error, StackTrace stack) {
      _loading = null;
      Error.throwWithStackTrace(error, stack);
    },
  );
}

/// Loads [library] before something of it is opened over the page (an editor).
/// False when that failed, which it says, or when [context] is gone.
Future<bool> loadForUse(BuildContext context, DeferredLibrary library) async {
  try {
    await library.load();
  } on Object {
    if (context.mounted) showAppSnack(context, kNetworkFailureMessage);
    return false;
  }
  return context.mounted;
}

/// A page from a [library] that is loaded first. When that fails (no network,
/// or a new version of the app was published meanwhile, whose parts do not fit
/// this one) it says so: Retry loads it again, and on the web, where only the
/// new version would help, the second time reloads the app.
class DeferredPage extends StatefulWidget {
  const DeferredPage({
    super.key,
    required this.library,
    required this.builder,
    this.mayReload = true,
    this.onReload,
  });

  final DeferredLibrary library;
  final WidgetBuilder builder;

  /// False for a part of a page that may hold unsent text: Retry never reloads
  /// the app.
  final bool mayReload;

  /// In place of reloading the browser's page, in tests.
  final VoidCallback? onReload;

  @override
  State<DeferredPage> createState() => _DeferredPageState();
}

class _DeferredPageState extends State<DeferredPage> {
  bool _failed = false;
  int _failures = 0;

  @override
  void initState() {
    super.initState();
    if (!widget.library.isLoaded) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await widget.library.load();
      if (mounted) setState(() {});
    } on Object {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _failures++;
      });
    }
  }

  void _retry() {
    final reload = widget.onReload ?? (kIsWeb ? reloadPage : null);
    if (widget.mayReload && _failures > 1 && reload != null) return reload();
    setState(() => _failed = false);
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.library.isLoaded) return widget.builder(context);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: _failed
          ? AppErrorView(
              error: const NetworkException(kNetworkFailureMessage),
              onRetry: _retry,
            )
          : const AppLoadingView(label: 'Loading the page'),
    );
  }
}
