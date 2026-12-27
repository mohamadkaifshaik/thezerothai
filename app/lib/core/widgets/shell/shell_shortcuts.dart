import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../theme/app_theme.dart';

/// One "go to" shortcut of the shell: `g` then [key] opens [label].
class ShellGoShortcut {
  const ShellGoShortcut({
    required this.key,
    required this.label,
    required this.onGo,
  });

  /// The second key, a lower-case letter.
  final String key;
  final String label;
  final VoidCallback onGo;
}

/// A request the shell's keyboard sends to whichever widget answers it first:
/// [request] calls the listeners in order, and the first one that can act
/// calls [claim]. [request] says whether one did.
class ShellKeyboardSignal extends ChangeNotifier {
  bool _claimed = false;

  /// Already answered by a listener earlier in this round.
  bool get claimed => _claimed;

  void claim() => _claimed = true;

  bool request() {
    _claimed = false;
    notifyListeners();
    return _claimed;
  }
}

/// The feed step of `j` (+1) and `k` (-1).
class ShellFeedSignal extends ShellKeyboardSignal {
  int _step = 0;

  /// The step of the current round.
  int get step => _step;

  bool requestStep(int step) {
    _step = step;
    return request();
  }
}

/// The signals of the shell's keyboard, for the widgets that answer them:
/// a search field focuses itself on [search], a feed moves on [feed] and
/// goes back to its top (or shows its new posts) on [top].
class ShellKeyboardScope extends InheritedWidget {
  const ShellKeyboardScope({
    super.key,
    required this.search,
    required this.feed,
    required this.top,
    required super.child,
  });

  final ShellKeyboardSignal search;
  final ShellFeedSignal feed;
  final ShellKeyboardSignal top;

  static ShellKeyboardScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellKeyboardScope>();

  @override
  bool updateShouldNotify(ShellKeyboardScope oldWidget) =>
      search != oldWidget.search ||
      feed != oldWidget.feed ||
      top != oldWidget.top;
}

/// Whether [context] can answer a keyboard signal now: on screen, its
/// tickers on (not an offstage tab or a page under another), and inside the
/// window.
bool shellKeyboardCanAnswer(BuildContext context) {
  if (!TickerMode.valuesOf(context).enabled) return false;
  final route = ModalRoute.of(context);
  if (route != null && !route.isCurrent) return false;
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return false;
  final view = View.of(context);
  final window = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return rect.overlaps(window);
}

/// A search field that the shell's `/` focuses while it is on screen: the
/// first text field inside [child] takes the focus. A page whose search opens
/// from a button passes [onOpen], called while no field is there.
class ShellSearchTarget extends StatefulWidget {
  const ShellSearchTarget({super.key, required this.child, this.onOpen});

  final Widget child;
  final VoidCallback? onOpen;

  @override
  State<ShellSearchTarget> createState() => _ShellSearchTargetState();
}

class _ShellSearchTargetState extends State<ShellSearchTarget> {
  ShellKeyboardSignal? _signal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final signal = ShellKeyboardScope.maybeOf(context)?.search;
    if (identical(signal, _signal)) return;
    _signal?.removeListener(_answer);
    _signal = signal?..addListener(_answer);
  }

  @override
  void dispose() {
    _signal?.removeListener(_answer);
    super.dispose();
  }

  void _answer() {
    final signal = _signal;
    if (signal == null || signal.claimed || !mounted) return;
    if (!shellKeyboardCanAnswer(context)) return;
    final field = _firstField(context);
    final open = widget.onOpen;
    if (field == null && open != null) {
      signal.claim();
      open();
      return;
    }
    if (field == null || !field.focusNode.canRequestFocus) return;
    signal.claim();
    field.focusNode.requestFocus();
  }

  static EditableText? _firstField(BuildContext context) {
    EditableText? found;
    void visit(Element element) {
      if (found != null) return;
      final widget = element.widget;
      if (widget is EditableText) {
        found = widget;
        return;
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// How long `g` waits for the second key.
const kShellGoTimeout = Duration(milliseconds: 1500);

/// The title of the shortcuts help.
const kKeyboardShortcutsTitle = 'Keyboard shortcuts';

/// The app's keyboard shortcuts while a shell page is on top (roadmap P2-2,
/// W8). Single keys, so never while a text field has the focus or with
/// Ctrl, Cmd or Alt held, and never under a dialog or another route:
///
/// - `n` a new post, `/` search, `?` this list,
/// - `g` then a letter: a page of the rail ([goShortcuts]),
/// - `j` and `k`: the next and previous post of the visible feed,
/// - `.`: the visible feed's top, or its new posts when already there,
/// - `l`, `r`, `b` on the selected post (handled by its feed row).
///
/// Read from [HardwareKeyboard], so the keys work wherever the focus is in
/// the shell (or nowhere).
class ShellShortcuts extends StatefulWidget {
  const ShellShortcuts({
    super.key,
    required this.child,
    required this.goShortcuts,
    this.onNewPost,
    this.onSearchElsewhere,
  });

  final Widget child;
  final List<ShellGoShortcut> goShortcuts;

  /// Opens the composer; null without posting.
  final VoidCallback? onNewPost;

  /// Called by `/` when no search field on screen takes the focus (goes to
  /// the page with one); null: nothing.
  final VoidCallback? onSearchElsewhere;

  @override
  State<ShellShortcuts> createState() => _ShellShortcutsState();
}

class _ShellShortcutsState extends State<ShellShortcuts> {
  final _search = ShellKeyboardSignal();
  final _feed = ShellFeedSignal();
  final _top = ShellKeyboardSignal();
  Timer? _goTimer;
  bool _helpOpen = false;
  bool _enabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.valuesOf(context).enabled;
    if (!_enabled) _goTimer?.cancel();
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _goTimer?.cancel();
    _search.dispose();
    _feed.dispose();
    _top.dispose();
    super.dispose();
  }

  bool get _awaitingGo => _goTimer?.isActive ?? false;

  static bool _typing() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorStateOfType<EditableTextState>() != null;
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted || !_enabled) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (_helpOpen || _typing()) return false;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) {
      return false;
    }
    final character = event.character;
    if (character == null || character.isEmpty) return false;
    if (_awaitingGo) {
      _goTimer?.cancel();
      for (final shortcut in widget.goShortcuts) {
        if (shortcut.key == character) {
          shortcut.onGo();
          return true;
        }
      }
      return false;
    }
    switch (character) {
      case 'n':
        final newPost = widget.onNewPost;
        if (newPost == null) return false;
        newPost();
        return true;
      case '/':
        if (_search.request()) return true;
        final elsewhere = widget.onSearchElsewhere;
        if (elsewhere == null) return false;
        elsewhere();
        // The page's field answers once it is built.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _search.request();
        });
        return true;
      case '?':
        unawaited(_showHelp());
        return true;
      case 'g':
        if (widget.goShortcuts.isEmpty) return false;
        _goTimer = Timer(kShellGoTimeout, () {});
        return true;
      case 'j':
        return _feed.requestStep(1);
      case 'k':
        return _feed.requestStep(-1);
      case '.':
        return _top.request();
    }
    return false;
  }

  Future<void> _showHelp() async {
    _helpOpen = true;
    try {
      await showKeyboardShortcutsHelp(
        context,
        goShortcuts: widget.goShortcuts,
        newPost: widget.onNewPost != null,
      );
    } finally {
      _helpOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => ShellKeyboardScope(
    search: _search,
    feed: _feed,
    top: _top,
    child: widget.child,
  );
}

/// The `?` list of the shell's shortcuts.
Future<void> showKeyboardShortcutsHelp(
  BuildContext context, {
  required List<ShellGoShortcut> goShortcuts,
  required bool newPost,
}) {
  final rows = <(String, String)>[
    if (newPost) ('n', 'New post'),
    ('/', 'Search'),
    ('j', 'Next post'),
    ('k', 'Previous post'),
    ('Enter', 'Open the selected post'),
    ('l', 'Like the selected post'),
    ('r', 'Reply to the selected post'),
    ('b', 'Save the selected post'),
    ('.', 'Back to top, or show new posts'),
    for (final go in goShortcuts) ('g then ${go.key}', 'Go to ${go.label}'),
    ('?', 'This list'),
    ('Esc', 'Close a dialog or sheet'),
  ];
  return showAppDialog<void>(
    context: context,
    builder: (dialogContext) => AppDialog(
      title: kKeyboardShortcutsTitle,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final (keys, what) in rows) _HelpRow(keys, what)],
      ),
      actions: [
        AppPillButton(
          label: 'Close',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

class _HelpRow extends StatelessWidget {
  const _HelpRow(this.keys, this.what);

  final String keys;
  final String what;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            SizedBox(
              width: 120,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 2,
                    ),
                    child: Text(
                      keys,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: Text(what, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
