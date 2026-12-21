part of 'composer_screen.dart';

// The phone composer (full screen under 600 dp): the author and audience on
// top, then the text and the post settings as pills, scrolling together.
// Below them a bar (the keyboard/tray toggle, quick chips and the counter)
// rides on one bottom panel that holds the keyboard or the attachment tray
// with the recent photos, never both.

const _phoneGutter = 16.0;
const _trayCircle = 56.0;
const _recentTile = 104.0;

/// The poll glyph of the phone composer (bars, no frame).
const _phonePollIcon = DzIconData([DzPathShape('M5 20V10M12 20V4M19 20v-7')]);

/// A light snackbar with why a tray tile is off (phones have no hover for
/// the tooltip).
void _showBlockedReason(BuildContext context, String reason) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(reason)));
}

/// The author's avatar and handle, and the audience pill when communities
/// can be chosen.
class _PhoneIdentityRow extends StatelessWidget {
  const _PhoneIdentityRow({
    required this.avatarUrl,
    required this.avatarName,
    required this.handle,
    required this.audience,
  });

  final String avatarUrl;
  final String avatarName;
  final String handle;
  final Widget? audience;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return Padding(
      padding: const EdgeInsets.fromLTRB(_phoneGutter, 14, _phoneGutter, 6),
      child: Row(
        children: [
          ExcludeSemantics(
            child: AppAvatar(
              url: avatarUrl,
              name: avatarName.isEmpty ? 'D 0' : avatarName,
              radius: 22,
              threadPost: true,
            ),
          ),
          const SizedBox(width: 12),
          if (handle.isNotEmpty)
            Flexible(
              child: Text(
                '@$handle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: light ? AppPostDetail.inkLight : null,
                ),
              ),
            ),
          if (audience case final audience?) ...[
            const SizedBox(width: 10),
            Flexible(child: audience),
          ],
        ],
      ),
    );
  }
}

/// The quick chips (trending tags, hashtag, mention) and the counter at the
/// end, as in the design: a stroke ring over `used/limit`.
class _PhoneQuickRow extends StatelessWidget {
  const _PhoneQuickRow({
    required this.trends,
    required this.onInsert,
    required this.remaining,
    required this.limit,
    this.leading,
  });

  /// The keyboard/tray toggle at the start of the bar.
  final Widget? leading;

  /// Trending tags are offered (search and trends on, a new post).
  final bool trends;

  /// Inserts a token at the cursor; null while the post is being sent.
  final void Function(String token, {bool trailingSpace})? onInsert;
  final int remaining;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final insert = onInsert;
    final chips = <Widget>[
      if (trends)
        TrendsLoader(
          child: Builder(
            builder: (context) {
              final tags = context.watch<TrendsCubit>().state.trends.take(2);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final trend in tags)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: _QuickChip(
                        label: '#${trend.tag}',
                        onPressed: insert == null
                            ? null
                            : () =>
                                  insert('#${trend.tag}', trailingSpace: true),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      _QuickChip(
        label: 'Hashtag',
        icon: DzIcons.hash,
        tooltip: 'Add hashtag',
        onPressed: insert == null ? null : () => insert('#'),
      ),
      const SizedBox(width: 8),
      _QuickChip(
        label: 'Mention',
        icon: DzIcons.at,
        tooltip: 'Mention someone',
        onPressed: insert == null ? null : () => insert('@'),
      ),
    ];
    // The bar that rides on the keyboard (or the tray): white, ruled above.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppComposerTray.sheet(context),
        border: Border(top: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 6),
        child: Row(
          children: [
            ?leading,
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: chips),
              ),
            ),
            const SizedBox(width: 8),
            _PhoneCounter(remaining: remaining, limit: limit),
          ],
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.onPressed,
    this.icon,
    this.tooltip,
  });

  final String label;
  final DzIconData? icon;
  final String? tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    final button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        backgroundColor: AppComposerTray.sheet(context),
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: AppPostDetail.controlBorder(context)),
        textStyle: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon case final icon?) ...[
            DzIcon(icon, size: 16),
            const SizedBox(width: 6),
          ],
          Text(label, maxLines: 1),
        ],
      ),
    );
    final tip = tooltip;
    return tip == null ? button : Tooltip(message: tip, child: button);
  }
}

/// The design's counter: a thin ring of the share used, over `used/limit`
/// ([CharacterCounter] says it, so the ring stays silent).
class _PhoneCounter extends StatelessWidget {
  const _PhoneCounter({required this.remaining, required this.limit});

  final int remaining;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final over = remaining < 0;
    final color = over
        ? theme.colorScheme.error
        : remaining < 20
        ? AppPalette.composerLimitInk
        : AppPalette.teal;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 30,
            child: CustomPaint(
              painter: _CounterRingPainter(
                used: limit <= 0 ? 1 : (limit - remaining) / limit,
                fill: color,
                track: AppPostDetail.rule(context),
              ),
            ),
          ),
        ),
        const SizedBox(height: 2),
        CharacterCounter(
          remaining: remaining,
          limit: limit,
          compactFraction: true,
        ),
      ],
    );
  }
}

class _CounterRingPainter extends CustomPainter {
  _CounterRingPainter({
    required this.used,
    required this.fill,
    required this.track,
  });

  final double used;
  final Color fill;
  final Color track;

  static const _stroke = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint..color = track);
    final sweep = used.clamp(0.0, 1.0) * 2 * math.pi;
    if (sweep > 0) {
      canvas.drawArc(rect, -math.pi / 2, sweep, false, paint..color = fill);
    }
  }

  @override
  bool shouldRepaint(_CounterRingPainter old) =>
      old.used != used || old.fill != fill || old.track != track;
}

/// The colours of a settings pill: outlined, or tinted when it holds a
/// choice other than the default.
({Color fill, Color ink, Color line}) _pillColors(
  BuildContext context, {
  required bool chosen,
}) {
  final theme = Theme.of(context);
  final light = theme.brightness == Brightness.light;
  if (chosen) {
    return (
      fill: light
          ? AppPostDetail.authorFillLight
          : theme.colorScheme.secondaryContainer,
      ink: light
          ? AppPostDetail.authorInkLight
          : theme.colorScheme.onSecondaryContainer,
      line: light ? AppPalette.teal : theme.colorScheme.secondary,
    );
  }
  return (
    fill: AppComposerTray.sheet(context),
    ink: light ? AppPostDetail.inkLight : theme.colorScheme.onSurface,
    line: AppPostDetail.controlBorder(context),
  );
}

/// A 40 dp pill inside a 48 dp target: an icon and a label, one button.
class _SettingsPill extends StatelessWidget {
  const _SettingsPill({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.chosen = false,
    this.semanticsLabel,
    this.hint,
    this.trailingChevron = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onPressed;
  final bool chosen;
  final String? semanticsLabel;
  final String? hint;
  final bool trailingChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _pillColors(context, chosen: chosen);
    final enabled = onPressed != null;
    final ink = enabled ? c.ink : theme.disabledColor;
    final radius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel ?? label,
      hint: hint,
      excludeSemantics: true,
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.xxl),
        child: Center(
          widthFactor: 1,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: Ink(
                decoration: BoxDecoration(
                  color: c.fill,
                  borderRadius: radius,
                  border: Border.all(color: c.line),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconTheme.merge(
                          data: IconThemeData(color: ink, size: 18),
                          child: icon,
                        ),
                        if (label.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: ink,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                        if (trailingChevron) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.arrow_drop_down, size: 20, color: ink),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The schedule pill's look for [ScheduleButton] (an [IconButton] whose
/// icon is the clock and the word).
ButtonStyle _schedulePillStyle(BuildContext context, {required bool chosen}) {
  final theme = Theme.of(context);
  final c = _pillColors(context, chosen: chosen);
  return IconButton.styleFrom(
    foregroundColor: c.ink,
    backgroundColor: c.fill,
    disabledForegroundColor: theme.disabledColor,
    disabledBackgroundColor: c.fill,
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    iconSize: 18,
    shape: StadiumBorder(side: BorderSide(color: c.line)),
    tapTargetSize: MaterialTapTargetSize.padded,
  );
}

/// "Everyone can reply ▾": opens the "Who can reply?" sheet.
class _ReplyAudiencePill extends StatelessWidget {
  const _ReplyAudiencePill({
    required this.audience,
    required this.enabled,
    required this.onChanged,
  });

  final ReplyAudience audience;
  final bool enabled;
  final ValueChanged<ReplyAudience> onChanged;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (anchor) => _SettingsPill(
        icon: Icon(replyAudienceIcon(audience)),
        label: audience.linkLabel,
        chosen: audience != ReplyAudience.everyone,
        hint: 'Choose who can reply',
        trailingChevron: true,
        onPressed: enabled
            ? () async {
                final picked = await showReplyAudienceSheet(
                  anchor,
                  selected: audience,
                  anchor: anchor,
                );
                if (picked != null) onChanged(picked);
              }
            : null,
      ),
    );
  }
}

/// The label pill: a tag icon alone until a label is chosen, then its name.
class _ContentLabelPill extends StatelessWidget {
  const _ContentLabelPill({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final PostContentLabel selected;
  final bool enabled;
  final ValueChanged<PostContentLabel> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = selected != PostContentLabel.none;
    return _SettingsPill(
      icon: const Icon(Icons.sell_outlined),
      label: chosen ? selected.displayLabel : '',
      chosen: chosen,
      semanticsLabel: chosen
          ? 'Label: ${selected.displayLabel}'
          : 'Add a label',
      hint: 'Choose a label for this post',
      onPressed: enabled
          ? () async {
              final picked = await showAppSheet<PostContentLabel>(
                context: context,
                material: const MaterialSheetOptions(showDragHandle: true),
                builder: (_) => _ContentLabelSheet(selected: selected),
              );
              if (picked != null) onChanged(picked);
            }
          : null,
    );
  }
}

class _ContentLabelSheet extends StatelessWidget {
  const _ContentLabelSheet({required this.selected});

  final PostContentLabel selected;

  static IconData _icon(PostContentLabel label) => switch (label) {
    PostContentLabel.none => Icons.label_off_outlined,
    PostContentLabel.fact => Icons.fact_check_outlined,
    PostContentLabel.opinion => Icons.chat_bubble_outline,
    PostContentLabel.rumor => Icons.hearing_outlined,
    PostContentLabel.humor => Icons.sentiment_satisfied_alt_outlined,
    PostContentLabel.question => Icons.help_outline,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  'Label this post',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ),
            for (final label in PostContentLabel.values)
              SheetOptionRow(
                icon: _icon(label),
                label: label.displayLabel,
                selected: label == selected,
                onTap: () => Navigator.of(context).pop(label),
                trailing: Icon(
                  label == selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: AppIconSize.lg,
                  color: label == selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}

/// One tile of the tray: the tool's own button (so its tooltip and rules
/// stay as on the other layouts) drawn as a tinted circle, its name under
/// it. Tapping a tile that a rule switched off says why.
class _TrayTool {
  const _TrayTool({
    required this.label,
    required this.tone,
    required this.button,
    this.blockedReason,
  });

  final String label;
  final ComposerTrayTone tone;

  /// Builds the tool's button with the tray's [style].
  final Widget Function(ButtonStyle style) button;

  /// Set when a rule (a poll, a GIF, a schedule) switched the tool off.
  final String? blockedReason;
}

ButtonStyle _trayCircleStyle(
  BuildContext context,
  ComposerTrayTone tone,
  double size,
) {
  final (fill, ink) = AppComposerTray.tone(context, tone);
  return ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? fill.withValues(alpha: fill.a * 0.5)
          : fill,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? ink.withValues(alpha: 0.38)
          : ink,
    ),
    overlayColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.12)),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? BorderSide(color: ink, width: 2)
          : BorderSide.none,
    ),
    fixedSize: WidgetStatePropertyAll(Size.square(size)),
    minimumSize: WidgetStatePropertyAll(Size.square(size)),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    iconSize: WidgetStatePropertyAll(size >= _trayCircle ? 24 : 22),
    shape: const WidgetStatePropertyAll(CircleBorder()),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

class _TrayTile extends StatelessWidget {
  const _TrayTile({required this.tool});

  final _TrayTool tool;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocked = tool.blockedReason;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: blocked == null
          ? null
          : () => _showBlockedReason(context, blocked),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tool.button(_trayCircleStyle(context, tool.tone, _trayCircle)),
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: Text(
              tool.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: blocked == null
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The phone composer's bottom panel, as in a chat app: one slot that holds
/// the keyboard or the attachment tray, never both. The page does not shrink
/// for the keyboard (the Scaffold leaves the inset to this panel), so the
/// bar above the slot sits on the keyboard, and swapping the keyboard for
/// the tray, or back, moves nothing above it.
///
/// The tray takes the keyboard's last height (until a keyboard has shown,
/// about 40% of the screen). It shows where no
/// keyboard is up until the person closes it (its handle, or Back); a
/// keyboard rising replaces it, and the tray stays under the keyboard until
/// the keyboard has settled, so the slot never jumps.
class _PhoneBottomPanel extends StatefulWidget {
  const _PhoneBottomPanel({
    super.key,
    required this.focusNode,
    required this.opened,
    required this.bar,
    required this.tools,
    required this.recent,
  });

  /// The text field's focus: the keyboard button gives it the keyboard.
  final FocusNode focusNode;

  /// Whether a tray opened with + is up: the screen lets Back close it.
  final ValueNotifier<bool> opened;

  /// The bar above the slot, given the keyboard/tray toggle to lead with.
  final Widget Function(Widget toggle) bar;
  final List<_TrayTool> tools;

  /// The recent photos strip, or null.
  final Widget? recent;

  @override
  State<_PhoneBottomPanel> createState() => _PhoneBottomPanelState();
}

class _PhoneBottomPanelState extends State<_PhoneBottomPanel> {
  /// The keyboard's height the last time it settled. The composer opens
  /// with the keyboard up, so this is known from the first moment.
  double? _keyboardHeight;

  /// The tray is chosen: it fills the slot while no keyboard is up.
  bool _tray = true;

  /// A keyboard is coming over the tray: the slot keeps the tray's height
  /// until the keyboard has settled.
  bool _hold = false;
  double _inset = 0;
  Timer? _settle;

  bool get _hasTray => widget.tools.isNotEmpty || widget.recent != null;

  /// The person opened the tray with +, over the keyboard (not the tray
  /// that rests in the slot while no keyboard is up).
  bool _openedValue = false;
  bool get _opened => _openedValue;

  // Told to the screen after the frame: this can change while it builds.
  set _opened(bool value) {
    if (_openedValue == value) return;
    _openedValue = value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.opened.value = _openedValue;
    });
  }

  /// System Back: closes a tray opened with +. True when it did.
  bool closeTray() {
    if (!_opened || !_tray) return false;
    _close();
    return true;
  }

  void _close() => setState(() {
    _tray = false;
    _hold = false;
    _opened = false;
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final rising = inset > _inset;
    _inset = inset;
    if (rising) {
      // The keyboard came up (the text was tapped, or the keyboard button):
      // it takes the tray's place.
      if (_tray) {
        _tray = false;
        _hold = true;
      }
      _opened = false;
      _settleIn(const Duration(milliseconds: 180));
    } else if (inset == 0 && !_tray) {
      _hold = false;
    }
  }

  void _settleIn(Duration delay) {
    _settle?.cancel();
    _settle = Timer(delay, () {
      if (!mounted) return;
      if (_inset > 0) _keyboardHeight = _inset;
      if (_hold) setState(() => _hold = false);
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  void _showTray() {
    // The text keeps its focus and cursor; only the keyboard goes.
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
    setState(() {
      _tray = true;
      _hold = false;
      _opened = true;
    });
  }

  void _showKeyboard() {
    final node = widget.focusNode;
    if (node.hasFocus) {
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
    } else {
      node.requestFocus();
    }
    setState(() {
      _tray = false;
      _hold = true;
      _opened = false;
    });
    // With no software keyboard (a hardware one), the tray still goes.
    _settleIn(const Duration(milliseconds: 600));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The navigation bar's room, which a keyboard covers.
    final pad = media.padding.bottom;
    final saved =
        _keyboardHeight ?? (media.size.height * 0.4).clamp(240.0, 360.0) + pad;
    final trayUp = _hasTray && (_tray || _hold);
    final height = trayUp ? math.max(saved, _inset) : math.max(_inset, pad);
    final animate = _inset == 0 && !media.disableAnimations;
    final keyboard = !_tray;
    final toggle = !_hasTray
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: AppTapArea(
              child: IconButton(
                tooltip: keyboard ? 'Show attachments' : 'Show keyboard',
                onPressed: keyboard ? _showTray : _showKeyboard,
                icon: keyboard
                    ? const DzIcon(DzIcons.plus, size: 22)
                    : const Icon(Icons.keyboard_outlined, size: 22),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: keyboard
                      ? AppComposerTray.tone(context, ComposerTrayTone.blue).$1
                      : Theme.of(context).colorScheme.onSurface,
                  foregroundColor: keyboard
                      ? AppComposerTray.tone(context, ComposerTrayTone.blue).$2
                      : Theme.of(context).colorScheme.surface,
                ),
              ),
            ),
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        widget.bar(toggle),
        AnimatedContainer(
          duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOutCubic,
          height: height,
          color: trayUp ? AppComposerTray.sheet(context) : null,
          child: trayUp
              ? ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: height,
                    maxHeight: height,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: pad),
                      child: _trayBody(context),
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _trayBody(BuildContext context) {
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Hide attachments',
          excludeSemantics: true,
          onTap: _close,
          child: InkWell(
            onTap: _close,
            // A full-width target around the 5px bar (the toggle and Back
            // close the tray too).
            child: SizedBox(
              height: 28,
              width: double.infinity,
              child: Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppPostDetail.controlBorder(context),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                _trayGrid(widget.tools),
                ?widget.recent,
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Three or four tiles a row, whichever leaves no lonely tile.
Widget _trayGrid(List<_TrayTool> tools) {
  final n = tools.length;
  if (n == 0) return const SizedBox.shrink();
  final perRow = n <= 4 ? n : (n % 4 == 0 || n > 6 ? 4 : 3);
  final rows = <List<_TrayTool>>[
    for (var i = 0; i < n; i += perRow)
      tools.sublist(i, math.min(i + perRow, n)),
  ];
  return Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = 0; j < perRow; j++)
                Expanded(
                  child: j < row.length
                      ? _TrayTile(tool: row[j])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ],
    ),
  );
}

/// The device's recent photos under the tray's tools: tap to attach (a
/// numbered badge gives the order), tap again to take it off. Asks for
/// access first; with limited access a last tile changes the shared photos.
class _RecentPhotosStrip extends StatefulWidget {
  const _RecentPhotosStrip({
    required this.source,
    required this.block,
    required this.submitting,
    required this.camera,
  });

  final RecentPhotosSource source;

  /// Why photos are off for a rule, or none.
  final ComposerBlock block;
  final bool submitting;

  /// The camera tile at the start, when the device has one.
  final CameraPhotoService? camera;

  @override
  State<_RecentPhotosStrip> createState() => _RecentPhotosStripState();
}

class _RecentPhotosStripState extends State<_RecentPhotosStrip> {
  RecentPhotosAccess? _access;
  List<RecentPhoto> _photos = const [];
  bool _asked = false;
  final Map<String, String> _attachmentOf = {};
  final Map<String, Future<Uint8List?>> _thumbs = {};
  final Set<String> _adding = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool ask = false}) async {
    try {
      final access = ask
          ? await widget.source.requestAccess()
          : await widget.source.access();
      final photos = access == RecentPhotosAccess.denied
          ? const <RecentPhoto>[]
          : await widget.source.recent();
      if (!mounted) return;
      setState(() {
        _access = access;
        _photos = photos;
        if (ask) _asked = true;
      });
    } on Object {
      // A library that cannot be read shows no strip; the Gallery tile and
      // "All photos" (the system picker) still work.
      if (mounted) setState(() => _access = RecentPhotosAccess.denied);
    }
  }

  String? get _blockedReason =>
      widget.block == ComposerBlock.none ? null : widget.block.photoTooltip;

  Future<void> _toggle(RecentPhoto photo) async {
    final cubit = context.read<AttachmentsCubit>();
    final attached = _attachmentOf[photo.id];
    if (attached != null && cubit.state.items.any((a) => a.id == attached)) {
      cubit.remove(attached);
      return;
    }
    if (widget.submitting || _adding.contains(photo.id)) return;
    if (_blockedReason case final reason?) {
      _showBlockedReason(context, reason);
      return;
    }
    if (cubit.state.isFull) {
      _showBlockedReason(context, '$kMaxPostImages photos is the limit');
      return;
    }
    _adding.add(photo.id);
    try {
      final bytes = await photo.loadBytes();
      if (!mounted || cubit.isClosed) return;
      if (bytes == null) {
        _showBlockedReason(context, kPickFailedMessage);
        return;
      }
      final before = {for (final a in cubit.state.items) a.id};
      // addImages adds the tile at once, then prepares it.
      unawaited(cubit.addImages([bytes]));
      for (final a in cubit.state.items) {
        if (!before.contains(a.id)) {
          setState(() => _attachmentOf[photo.id] = a.id);
          break;
        }
      }
    } finally {
      _adding.remove(photo.id);
    }
  }

  Future<void> _takePhoto() async {
    final camera = widget.camera;
    if (camera == null) return;
    if (_blockedReason case final reason?) {
      _showBlockedReason(context, reason);
      return;
    }
    final cubit = context.read<AttachmentsCubit>();
    if (cubit.state.isFull) {
      _showBlockedReason(context, '$kMaxPostImages photos is the limit');
      return;
    }
    final Uint8List? bytes;
    try {
      bytes = await camera.takePhoto();
    } on Object {
      if (mounted) _showBlockedReason(context, kPickFailedMessage);
      return;
    }
    if (bytes == null || !mounted || cubit.isClosed) return;
    unawaited(cubit.addImages([bytes]));
    // The new shot is now the newest photo of the library.
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    if (access == null) return const SizedBox(height: _recentTile + 44);
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final muted = light
        ? AppPostDetail.mutedLight
        : theme.colorScheme.onSurfaceVariant;
    if (access == RecentPhotosAccess.denied) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(_phoneGutter, 0, _phoneGutter, 4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppPostDetail.rule(context)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              children: [
                Icon(Icons.photo_library_outlined, color: muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'See your recent photos here',
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ),
                TextButton(
                  onPressed: _asked
                      ? widget.source.openSettings
                      : () => _load(ask: true),
                  child: Text(_asked ? 'Open settings' : 'Allow'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_photos.isEmpty && widget.camera == null) {
      return const SizedBox.shrink();
    }
    return BlocBuilder<AttachmentsCubit, AttachmentsState>(
      buildWhen: (a, b) => !identical(a.items, b.items),
      builder: (context, attachments) {
        final ids = [for (final a in attachments.items) a.id];
        int? order(RecentPhoto p) {
          final id = _attachmentOf[p.id];
          final i = id == null ? -1 : ids.indexOf(id);
          return i < 0 ? null : i + 1;
        }

        final picked = _photos.where((p) => order(p) != null).length;
        final dimmed = _blockedReason != null || widget.submitting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                _phoneGutter,
                0,
                8,
                4,
              ),
              child: Row(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Recent',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      picked == 0 ? '' : '$picked selected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ),
                  TextButton(
                    onPressed: dimmed || attachments.isFull
                        ? null
                        : () => context.read<AttachmentsCubit>().pick(),
                    child: const Text('All photos'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: _recentTile,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  if (widget.camera != null)
                    _RecentCameraTile(enabled: !dimmed, onTap: _takePhoto),
                  for (final (i, photo) in _photos.indexed)
                    _RecentPhotoTile(
                      thumbnail: _thumbs.putIfAbsent(
                        photo.id,
                        photo.loadThumbnail,
                      ),
                      position: i + 1,
                      order: order(photo),
                      dimmed: dimmed && order(photo) == null,
                      onTap: () => _toggle(photo),
                    ),
                  if (access == RecentPhotosAccess.limited)
                    _RecentManageTile(
                      onTap: () async {
                        await widget.source.manageLimited();
                        await _load();
                      },
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RecentCameraTile extends StatelessWidget {
  const _RecentCameraTile({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final fill = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    final ink = light ? AppPalette.white : theme.colorScheme.surface;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: 'Take a photo',
        excludeSemantics: true,
        onTap: enabled ? onTap : null,
        child: Material(
          color: enabled ? fill : fill.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox.square(
              dimension: _recentTile,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DzIcon(DzIcons.camera, size: 28, color: ink),
                  const SizedBox(height: 6),
                  Text(
                    'Camera',
                    maxLines: 1,
                    style: theme.textTheme.labelLarge?.copyWith(color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentPhotoTile extends StatelessWidget {
  const _RecentPhotoTile({
    required this.thumbnail,
    required this.position,
    required this.order,
    required this.dimmed,
    required this.onTap,
  });

  final Future<Uint8List?> thumbnail;

  /// 1-based place in the strip, for the spoken label.
  final int position;

  /// 1-based place among the post's media when attached, else null.
  final int? order;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = order != null;
    final radius = BorderRadius.circular(12);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: Semantics(
        button: true,
        selected: selected,
        label: selected
            ? 'Recent photo $position, attached as photo $order'
            : 'Recent photo $position',
        hint: selected ? 'Remove from the post' : 'Add to the post',
        excludeSemantics: true,
        onTap: onTap,
        child: Opacity(
          opacity: dimmed ? 0.4 : 1,
          child: GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: radius,
              child: SizedBox.square(
                dimension: _recentTile,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: theme.colorScheme.surfaceContainerHigh),
                    FutureBuilder<Uint8List?>(
                      future: thumbnail,
                      builder: (context, snap) {
                        final bytes = snap.data;
                        if (bytes == null) return const SizedBox.shrink();
                        return AnimatedScale(
                          scale: selected ? 1.06 : 1,
                          duration: const Duration(milliseconds: 150),
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            cacheWidth: 240,
                          ),
                        );
                      },
                    ),
                    if (selected)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          border: Border.all(color: AppPalette.teal, width: 3),
                        ),
                      ),
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected
                              ? AppPalette.tealText
                              : AppPalette.attachmentCountScrim.withValues(
                                  alpha: 0.3,
                                ),
                          border: Border.all(color: AppPalette.white, width: 2),
                        ),
                        child: selected
                            ? Text(
                                '$order',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppPalette.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentManageTile extends StatelessWidget {
  const _RecentManageTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Choose which photos to share',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox.square(
            dimension: _recentTile,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.add_photo_alternate_outlined),
                const SizedBox(height: 6),
                Text('Manage', style: theme.textTheme.labelLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The phone page's body, below the safe area.
extension _ComposerPhonePage on _ComposerViewState {
  Widget _phonePage(
    BuildContext context,
    ComposerState state, {
    required bool isQuote,
    required _ComposerSnapshot snapshot,
    required ComposerAttachmentRules rules,
    required bool attachBusy,
    required Widget post,
  }) {
    final cubit = context.read<ComposerCubit>();
    final scheduling = snapshot.scheduling;
    final submitting = state.isSubmitting;
    final poll = state.poll;
    final media = widget.mediaEnabled;
    final camera = media ? context.read<CameraPhotoService?>() : null;
    final recent = media ? context.read<RecentPhotosSource?>() : null;
    final audience = cubit.canChooseCommunity
        ? Builder(
            builder: (pill) => AudiencePill(
              audience: state.audience,
              mobilePost: true,
              onTap: submitting
                  ? null
                  : () => _chooseAudience(context, state, pill),
            ),
          )
        : null;
    final trends =
        !isQuote &&
        context.read<TrendsCubit?>() != null &&
        isFeatureEnabled(context, kFeatureSearch) &&
        isFeatureEnabled(context, kFeatureTrends);

    String? photoBlock() =>
        rules.photo == ComposerBlock.none ? null : rules.photo.photoTooltip;
    final tools = <_TrayTool>[
      if (media)
        _TrayTool(
          label: 'Gallery',
          tone: ComposerTrayTone.blue,
          blockedReason: photoBlock(),
          button: (style) => AddPhotoButton(
            block: rules.photo,
            style: style,
            outlineIcon: const DzIcon(DzIcons.image),
          ),
        ),
      if (camera != null)
        _TrayTool(
          label: 'Camera',
          tone: ComposerTrayTone.green,
          blockedReason: photoBlock(),
          button: (style) =>
              _CameraButton(camera: camera, block: rules.photo, style: style),
        ),
      if (media)
        _TrayTool(
          label: 'Video',
          tone: ComposerTrayTone.cyan,
          blockedReason: state.hasPoll
              ? "Polls can't have a video"
              : state.hasAttachments
              ? 'One video per post, without photos'
              : null,
          button: (style) => _AddVideoButton(
            enabled:
                !submitting &&
                !attachBusy &&
                !state.hasAttachments &&
                !state.hasPoll,
            style: style,
            icon: const DzIcon(DzIcons.video),
          ),
        ),
      if (rules.showGif)
        _TrayTool(
          label: 'GIF',
          tone: ComposerTrayTone.pink,
          blockedReason: rules.gif == ComposerBlock.none
              ? null
              : rules.gif.gifTooltip,
          button: (style) => ComposerGifButton(
            block: rules.gif,
            enabled: !submitting && !attachBusy,
            style: style,
            icon: const Icon(Icons.gif_box_outlined),
            onPressed: () => context.read<AttachmentsCubit>().pickGif(),
          ),
        ),
      if (rules.showPoll)
        _TrayTool(
          label: 'Poll',
          tone: ComposerTrayTone.amber,
          blockedReason: rules.poll == ComposerBlock.none
              ? null
              : rules.poll.pollTooltip,
          button: (style) => ComposerPollButton(
            block: rules.poll,
            enabled: !submitting,
            selected: state.hasPoll,
            style: style,
            outlineIcon: const DzIcon(_phonePollIcon),
            onPressed: state.hasPoll
                ? _questionFocus.requestFocus
                : cubit.pollAdded,
          ),
        ),
      if (!isQuote && isFeatureEnabled(context, kFeaturePosts))
        _TrayTool(
          label: 'Article',
          tone: ComposerTrayTone.violet,
          button: (style) => ComposerArticleButton(
            enabled: !submitting,
            style: style,
            outlineIcon: const DzIcon(DzIcons.document),
            onPressed: () => context.push(AppRouter.articlesPath),
          ),
        ),
    ];

    final settings = <Widget>[
      if (cubit.canChooseReplyAudience)
        _ReplyAudiencePill(
          audience: state.replyAudience,
          enabled: !submitting,
          onChanged: cubit.replyAudienceChanged,
        ),
      if (snapshot.canSchedule)
        ScheduleButton(
          scheduled: scheduling,
          enabled: !submitting && rules.schedule == ComposerBlock.none,
          tooltip: rules.schedule.scheduleTooltip,
          label: scheduling ? 'Scheduled' : 'Schedule',
          style: _schedulePillStyle(context, chosen: scheduling),
          outlineIcon: DzIcon(
            scheduling ? DzIcons.calendarCheck : DzIcons.clock,
            size: 18,
          ),
          onPressed: () => _openSchedule(context),
        ),
      if (cubit.canChooseContentLabel)
        _ContentLabelPill(
          selected: state.contentLabel,
          enabled: !submitting,
          onChanged: cubit.contentLabelChanged,
        ),
    ];

    final inset = const EdgeInsets.symmetric(horizontal: _phoneGutter);
    return Column(
      children: [
        _ComposerHeader(
          title: isQuote ? 'Quote' : 'New post',
          mobilePost: true,
          onClose: submitting ? null : () => _requestClose(context),
          onDrafts: cubit.draftsActive ? () => _openDrafts(context) : null,
          post: post,
        ),
        // The header announces "Scheduling post"; this bar is only the
        // picture of it.
        if (submitting && scheduling)
          const ExcludeSemantics(child: LinearProgressIndicator(minHeight: 2)),
        Expanded(
          // Tab goes through the whole post, below the fold too, before the
          // bar and the tray.
          child: FocusTraversalGroup(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (scheduling)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ScheduleLine(
                        publishAt: state.scheduledAt!,
                        enabled: !submitting,
                        onTap: () => _openSchedule(context),
                      ),
                    ),
                  if (scheduling && state.hasAttachments)
                    const Padding(
                      padding: EdgeInsetsDirectional.fromSTEB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      child: ScheduleImagesNote(compact: true),
                    ),
                  _PhoneIdentityRow(
                    avatarUrl: widget.avatarUrl,
                    avatarName: widget.avatarName,
                    handle: widget.handle,
                    audience: audience,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _phoneGutter,
                      8,
                      _phoneGutter,
                      8,
                    ),
                    child: _questionArea(
                      context,
                      state,
                      isQuote,
                      scrolls: true,
                      mobilePost: true,
                    ),
                  ),
                  Padding(
                    padding: inset,
                    // The hint lays itself out as a row's child.
                    child: Row(
                      children: [
                        DraftProblemHint(
                          problem: state.draft.problem,
                          limit: state.draft.maxCodePoints,
                        ),
                      ],
                    ),
                  ),
                  if (media && state.hasAttachments)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _phoneGutter,
                        4,
                        _phoneGutter,
                        8,
                      ),
                      child: AttachmentGrid(
                        enabled: !submitting,
                        mobilePost: true,
                      ),
                    ),
                  if (isQuote)
                    Padding(
                      padding: inset,
                      child: _QuotePreview(
                        preview: widget.quotePreview,
                        inTextColumn: true,
                      ),
                    ),
                  if (poll != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _phoneGutter,
                        4,
                        _phoneGutter,
                        12,
                      ),
                      child: ComposerPollBuilder(
                        poll: poll,
                        durationClamped: state.pollDurationClamped,
                        enabled: !submitting,
                        onChoiceChanged: cubit.pollChoiceChanged,
                        onChoiceAdded: cubit.pollChoiceAdded,
                        onChoiceRemoved: cubit.pollChoiceRemoved,
                        onLengthChanged: cubit.pollDurationChanged,
                        onRemove: cubit.pollRemoved,
                      ),
                    ),
                  if (state.hasPlan)
                    _PlanPreview(
                      preview: widget.planPreview,
                      onRemove: submitting ? null : cubit.removePlan,
                    ),
                  // The post's settings scroll with the text, so they never
                  // cover what is being typed.
                  if (settings.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _phoneGutter,
                        4,
                        _phoneGutter,
                        12,
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: settings,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        _PhoneBottomPanel(
          key: _phonePanel,
          opened: _phoneTrayOpened,
          focusNode: _questionFocus,
          tools: tools,
          recent: recent == null
              ? null
              : _RecentPhotosStrip(
                  source: recent,
                  block: rules.photo,
                  submitting: submitting,
                  camera: camera,
                ),
          bar: (toggle) => _PhoneQuickRow(
            leading: toggle,
            trends: trends,
            onInsert: submitting
                ? null
                : (token, {trailingSpace = false}) =>
                      _insertText(context, token, trailingSpace: trailingSpace),
            remaining: state.draft.remaining,
            limit: state.draft.maxCodePoints,
          ),
        ),
      ],
    );
  }
}

/// The tray's Camera tile: one photo from the camera, added like a picked
/// one. Off for the same reasons as Gallery.
class _CameraButton extends StatelessWidget {
  const _CameraButton({
    required this.camera,
    required this.block,
    required this.style,
  });

  final CameraPhotoService camera;
  final ComposerBlock block;
  final ButtonStyle style;

  @override
  Widget build(BuildContext context) {
    final submitting = context.select(
      (ComposerCubit c) => c.state.isSubmitting,
    );
    return BlocSelector<AttachmentsCubit, AttachmentsState, (bool, bool)>(
      selector: (state) => (state.isFull, state.isBusy),
      builder: (context, flags) {
        final (full, busy) = flags;
        final off = submitting || full || busy || block != ComposerBlock.none;
        return IconButton(
          tooltip: block != ComposerBlock.none
              ? block.photoTooltip
              : full
              ? '$kMaxPostImages photos is the limit'
              : 'Take a photo',
          style: style,
          icon: const DzIcon(DzIcons.camera),
          onPressed: off
              ? null
              : () async {
                  final attachments = context.read<AttachmentsCubit>();
                  final Uint8List? bytes;
                  try {
                    bytes = await camera.takePhoto();
                  } on Object {
                    if (context.mounted) {
                      _showBlockedReason(context, kPickFailedMessage);
                    }
                    return;
                  }
                  if (bytes != null && !attachments.isClosed) {
                    unawaited(attachments.addImages([bytes]));
                  }
                },
        );
      },
    );
  }
}
