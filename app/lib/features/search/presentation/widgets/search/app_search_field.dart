import 'dart:ui' as ui show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/widgets/shell/shell_shortcuts.dart';
import '../../../../../core/telemetry/analytics_event.dart';
import '../../../../../core/telemetry/usage_reporter.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../../shared/widgets/user/verified_badge.dart';
import '../../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../data/recent_searches_store.dart';
import '../../../data/search_repository.dart';
import '../../../domain/search_feature_flags.dart';
import '../../../domain/search_query.dart';
import '../../../domain/search_routes.dart';
import '../../bloc/search_suggestions_cubit.dart';

/// Spoken label of the field.
const kSearchFieldLabel = 'Search query';

/// Text shown when the field has no recents yet.
const kSearchEmptyHint = 'Try searching for people or #hashtags';

/// The quiet hint shown under a RATE_LIMITED typeahead.
const kSearchRateLimitedHint =
    'Suggestions are paused for a moment. Press Enter to search.';

/// Called with `SearchQuery.canonical` when a search is submitted.
typedef SearchSubmitted = void Function(BuildContext context, String canonical);

enum _Kind { submit, recent, tag, person }

class _Entry {
  const _Entry(this.kind, this.value, {this.person, this.trend});
  final _Kind kind;
  final String value;
  final UserListItem? person;
  final Trend? trend;
}

/// The search pill with its suggestions overlay (`FEATURE_SEARCH`).
///
/// - Absent (`SizedBox.shrink`) while `search` is not in
///   `GetMe.enabled_features`; needs a [SearchRepository], a
///   [RecentSearchesStore] and the `OnboardingBloc` above it.
/// - Focus opens the overlay: "Recent" (with "Clear all") for an empty field;
///   while typing, "Search for ...", hashtag suggestions (needs `trends`) and
///   people. See `SearchSuggestionsCubit` for the call rules (300 ms debounce,
///   at least 2 characters).
/// - Enter, or a row, records the search and calls [onSubmitted]; the default
///   pushes `/search?q=` (owns the screen). A person row calls
///   [onPersonSelected] (default: pushes the profile).
/// - Keyboard: Arrow Down / Up move through the rows, Enter picks, Escape
///   closes. The overlay is a floating panel under the pill as wide as it.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    this.onSubmitted,
    this.onPersonSelected,
    this.autofocus = false,
    this.initialText = '',
    this.hintText = 'Search',
    this.debounce = kSuggestionsDebounce,
    this.raised = false,
    this.phoneResults = false,
    this.phoneExplore = false,
    this.focusNode,
    this.onFocusChanged,
    this.touchPadding = 0,
  });

  final SearchSubmitted? onSubmitted;
  final void Function(BuildContext context, UserListItem person)?
  onPersonSelected;
  final bool autofocus;

  /// Text to start with (the results screen shows the current query).
  final String initialText;
  final String hintText;
  final Duration debounce;

  /// The filled Explore search pill.
  final bool raised;

  /// The compact, filled pill in the phone results header.
  final bool phoneResults;
  final bool phoneExplore;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onFocusChanged;

  /// Clear space above and below the drawn pill that is still the field's:
  /// its touch target and its semantic bounds. The pill is drawn that much
  /// shorter than the field's box (the phone Explore header's 44 dp pill in a
  /// 48 dp target).
  final double touchPadding;

  /// The fill of the 44 dp search pill (Explore, the Messages inbox): the
  /// light container on light, the raised container on dark.
  static Color pillFill(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainerHigh
        : AppPalette.lightContainerHigh;
  }

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _fieldKey = GlobalKey();
  late final TextEditingController _text = TextEditingController(
    text: widget.initialText,
  );
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  SearchSuggestionsCubit? _cubit;
  int _active = -1;
  double? _lastWidth;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    // Mounted while the given focus node already has focus (a parent rebuilt
    // its header around the field when it gained focus, e.g. Explore's
    // Cancel): no focus change will come, so open the panel as one would.
    if (_focus.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focus.hasFocus && !_portal.isShowing) _onFocus();
      });
    }
  }

  @override
  void didUpdateWidget(AppSearchField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    _text.dispose();
    _cubit?.close();
    super.dispose();
  }

  SearchSuggestionsCubit _ensureCubit() {
    final onboarding = context.read<OnboardingBloc>().state;
    final existing = _cubit;
    if (existing != null) return existing;
    final cubit = _cubit = SearchSuggestionsCubit(
      repository: context.read<SearchRepository>(),
      store: context.read<RecentSearchesStore>(),
      // Recent searches are device storage keyed by the signed-in account
      // (the Firebase uid), never by the server-issued API user id.
      uid: context.read<AuthBloc?>()?.state.user?.uid ?? '',
      trendsEnabled: onboarding.enabledFeatures.contains(kFeatureTrends),
      debounce: widget.debounce,
    );
    // Text the screen put in the field (the results page shows its own query)
    // is not typed: it asks nothing until the user edits it.
    if (_text.text != widget.initialText) cubit.textChanged(_text.text);
    return cubit;
  }

  void _onFocus() {
    widget.onFocusChanged?.call(_focus.hasFocus);
    if (_focus.hasFocus) {
      _ensureCubit().loadRecents();
      if (!_portal.isShowing) _portal.show();
    } else if (_portal.isShowing) {
      _portal.hide();
    }
    setState(() => _active = -1);
  }

  List<_Entry> _entries(SearchSuggestionsState s) {
    if (s.blank) {
      return [for (final r in s.recents) _Entry(_Kind.recent, r)];
    }
    final q = SearchQuery.parse(s.text);
    return [
      if (_submittable(q)) _Entry(_Kind.submit, q.canonical),
      for (final t in s.tags) _Entry(_Kind.tag, '#${t.tag}', trend: t),
      for (final p in s.people)
        _Entry(_Kind.person, '@${p.user.handle}', person: p),
    ];
  }

  /// A search the results screen can answer or explain; empty, invalid, too
  /// long and 1-character people queries stay in the box.
  static bool _submittable(SearchQuery q) =>
      q.isValid || q.issue == SearchQueryIssue.unsupported;

  void _submitText(String raw) {
    final q = SearchQuery.parse(raw);
    if (!_submittable(q)) return;
    _go(q.canonical);
  }

  void _go(String canonical) {
    final parsed = SearchQuery.parse(canonical);
    if (parsed.isValid) {
      _cubit?.remember(canonical);
      // The kind only, never the text. `#tag` looks for a hashtag; a
      // handle or a word looks for people (a word also matches the tag).
      UsageScope.of(context).log(
        SearchUsed(
          type: parsed.kind == SearchQueryKind.tag
              ? SearchType.hashtag
              : SearchType.people,
        ),
      );
    }
    _text.value = TextEditingValue(
      text: canonical,
      selection: TextSelection.collapsed(offset: canonical.length),
    );
    _focus.unfocus();
    final callback = widget.onSubmitted;
    if (callback != null) {
      callback(context, canonical);
    } else {
      context.push(searchResultsLocation(canonical));
    }
  }

  void _activate(_Entry e) {
    if (e.kind != _Kind.person) {
      _go(e.value);
      return;
    }
    UsageScope.of(context).log(const SearchUsed(type: SearchType.people));
    _cubit?.remember(e.value);
    _focus.unfocus();
    final callback = widget.onPersonSelected;
    if (callback != null) {
      callback(context, e.person!);
    } else {
      context.push(AppRouter.profilePath(e.person!.user.handle));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _focus.unfocus();
      return KeyEventResult.handled;
    }
    final cubit = _cubit;
    if (cubit == null) return KeyEventResult.ignored;
    final count = _entries(cubit.state).length;
    if (count == 0) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _active = (_active + 1) % count);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _active = _active <= 0 ? count - 1 : _active - 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onSubmittedByKeyboard(String raw) {
    final cubit = _cubit;
    if (cubit != null && _active >= 0) {
      final entries = _entries(cubit.state);
      if (_active < entries.length) {
        _activate(entries[_active]);
        return;
      }
    }
    _submitText(raw);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<OnboardingBloc, bool>(
      (b) => b.state.enabledFeatures.contains(kFeatureSearch),
    );
    if (!enabled) return const SizedBox.shrink();
    final cubit = _ensureCubit();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = widget.phoneResults || widget.phoneExplore;
    final filled = widget.raised || compact;
    final lightResults =
        widget.phoneResults && theme.brightness == Brightness.light;
    final colors = context.appColors;
    return BlocProvider.value(
      value: cubit,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (_portal.isShowing &&
              _lastWidth != null &&
              (_lastWidth! - width).abs() > 0.5) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _portal.isShowing) setState(() {});
            });
          }
          _lastWidth = width;
          return CompositedTransformTarget(
            link: _link,
            child: OverlayPortal(
              controller: _portal,
              overlayChildBuilder: (_) => _panel(cubit),
              child: Focus(
                onKeyEvent: _onKey,
                // The shell's `/` shortcut focuses the field on screen.
                child: ShellSearchTarget(
                  child: Semantics(
                    label: kSearchFieldLabel,
                    child: TextField(
                      key: _fieldKey,
                      controller: _text,
                      focusNode: _focus,
                      autofocus: widget.autofocus,
                      textInputAction: TextInputAction.search,
                      onChanged: (t) {
                        _active = -1;
                        cubit.textChanged(t);
                      },
                      onSubmitted: _onSubmittedByKeyboard,
                      style: compact
                          ? theme.textTheme.bodyLarge?.copyWith(
                              fontSize: widget.phoneExplore ? 15 : 16,
                              height: widget.phoneExplore ? 1.2 : 1.25,
                              letterSpacing: 0,
                              color: lightResults
                                  ? AppPostDetail.inkLight
                                  : null,
                            )
                          : theme.textTheme.bodyLarge,
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        hintStyle: widget.phoneExplore
                            ? TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w400,
                              )
                            : null,
                        isDense: true,
                        filled: filled,
                        fillColor: lightResults
                            ? AppPostDetail.repliesBackgroundLight
                            : filled
                            ? AppSearchField.pillFill(context)
                            : null,
                        prefixIcon: compact
                            ? Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: 14,
                                  end: widget.phoneExplore ? 4 : 6,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: DzIcon(
                                    DzIcons.search,
                                    size: 18,
                                    strokeWidth: 2,
                                    color: lightResults
                                        ? AppPostDetail.mutedLight
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : Icon(
                                Icons.search,
                                size: AppIconSize.md,
                                color: colors.secondaryOnRaised,
                              ),
                        prefixIconConstraints: BoxConstraints(
                          minWidth: widget.phoneExplore
                              ? 36
                              : compact
                              ? 38
                              : AppSpacing.xxl,
                          minHeight: compact ? 44 : AppSpacing.xxl,
                        ),
                        suffixIcon: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _text,
                          builder: (context, value, _) => value.text.isEmpty
                              ? const SizedBox.shrink()
                              : IconButton(
                                  tooltip: 'Clear search',
                                  style: compact
                                      ? IconButton.styleFrom(
                                          fixedSize: const Size(48, 44),
                                          minimumSize: const Size(48, 44),
                                          padding: EdgeInsets.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        )
                                      : null,
                                  icon: compact
                                      ? DzIcon(
                                          DzIcons.close,
                                          size: 16,
                                          strokeWidth: 2.4,
                                          color: lightResults
                                              ? AppPalette.notificationReplyInk
                                              : scheme.onSurface,
                                        )
                                      : const Icon(Icons.cancel, size: 20),
                                  constraints: BoxConstraints(
                                    minWidth: compact
                                        ? 48
                                        : AppSpacing.minTapTarget,
                                    minHeight: compact
                                        ? 44
                                        : AppSpacing.minTapTarget,
                                  ),
                                  onPressed: () {
                                    _text.clear();
                                    _active = -1;
                                    cubit.textChanged('');
                                    _focus.requestFocus();
                                  },
                                ),
                        ),
                        suffixIconConstraints: compact
                            ? const BoxConstraints(minWidth: 48)
                            : null,
                        border: _pillBorder(
                          filled ? Colors.transparent : scheme.outlineVariant,
                          widget.touchPadding,
                        ),
                        enabledBorder: _pillBorder(
                          filled ? Colors.transparent : scheme.outlineVariant,
                          widget.touchPadding,
                        ),
                        focusedBorder: _pillBorder(
                          scheme.primary,
                          widget.touchPadding,
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          vertical: widget.phoneExplore ? 0 : AppSpacing.smd,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static OutlineInputBorder _pillBorder(Color color, double inset) {
    final radius = BorderRadius.circular(AppRadius.pill);
    final side = BorderSide(color: color);
    return inset <= 0
        ? OutlineInputBorder(borderRadius: radius, borderSide: side)
        : _InsetPillBorder(
            inset: inset,
            borderRadius: radius,
            borderSide: side,
          );
  }

  Widget _panel(SearchSuggestionsCubit cubit) {
    final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    final width = box?.size.width ?? AppSize.sideColumn;
    final height = box?.size.height ?? AppSpacing.xxl;
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        // Under the drawn pill, not under the clear space around it.
        offset: Offset(0, height - widget.touchPadding + AppSpacing.xs),
        child: TextFieldTapRegion(
          child: SizedBox(
            width: width,
            child: BlocBuilder<SearchSuggestionsCubit, SearchSuggestionsState>(
              bloc: cubit,
              builder: (context, state) => _Panel(
                state: state,
                entries: _entries(state),
                active: _active,
                onActivate: _activate,
                onClearAll: cubit.clearRecents,
                onRemove: cubit.removeRecent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An [OutlineInputBorder] drawn (outline and fill) [inset] dp inside the
/// top and bottom of the field's box, so the box is a taller touch target
/// than the pill it shows.
class _InsetPillBorder extends OutlineInputBorder {
  const _InsetPillBorder({
    required this.inset,
    super.borderSide,
    super.borderRadius,
  });

  final double inset;

  Rect _drawn(Rect rect) => Rect.fromLTRB(
    rect.left,
    rect.top + inset,
    rect.right,
    rect.bottom - inset,
  );

  @override
  _InsetPillBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _InsetPillBorder(
    inset: inset,
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  _InsetPillBorder scale(double t) => _InsetPillBorder(
    inset: inset * t,
    borderSide: borderSide.scale(t),
    borderRadius: borderRadius * t,
  );

  // Between the enabled and the focused border the inset stays.
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is _InsetPillBorder) {
      return _InsetPillBorder(
        inset: ui.lerpDouble(a.inset, inset, t)!,
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is _InsetPillBorder) {
      return _InsetPillBorder(
        inset: ui.lerpDouble(inset, b.inset, t)!,
        borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
        borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!,
      );
    }
    return super.lerpTo(b, t);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      super.getInnerPath(_drawn(rect), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      super.getOuterPath(_drawn(rect), textDirection: textDirection);

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) => super.paintInterior(
    canvas,
    _drawn(rect),
    paint,
    textDirection: textDirection,
  );

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) => super.paint(
    canvas,
    _drawn(rect),
    gapStart: gapStart,
    gapExtent: gapExtent,
    gapPercentage: gapPercentage,
    textDirection: textDirection,
  );

  @override
  bool operator ==(Object other) =>
      other is _InsetPillBorder && other.inset == inset && super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, inset);
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.state,
    required this.entries,
    required this.active,
    required this.onActivate,
    required this.onClearAll,
    required this.onRemove,
  });

  final SearchSuggestionsState state;
  final List<_Entry> entries;
  final int active;
  final void Function(_Entry) onActivate;
  final VoidCallback onClearAll;
  final void Function(String) onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final blank = state.blank;
    final height = MediaQuery.sizeOf(context).height;
    return Semantics(
      container: true,
      label: 'Search suggestions',
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (blank) _recentHeader(context),
                if (blank && entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      kSearchEmptyHint,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.secondaryOnRaised,
                      ),
                    ),
                  ),
                for (var i = 0; i < entries.length; i++)
                  _row(context, entries[i], i == active),
                if (!blank && state.rateLimited)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      kSearchRateLimitedHint,
                      key: const ValueKey('search-rate-limited-hint'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.secondaryOnRaised,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recentHeader(BuildContext context) {
    if (state.recents.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'Recent',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Flexible(
            child: TextButton(
              onPressed: onClearAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTapTarget,
                  AppSpacing.minTapTarget,
                ),
              ),
              child: const Text(
                'Clear all',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, _Entry e, bool highlighted) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: colors.secondaryOnRaised,
    );
    final bold = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final person = e.person?.user;
    final verified = person == null
        ? null
        : verifiedKindOf(
            brand: person.verified,
            subscriber: person.subscriptionVerified,
          );
    final (String label, Widget lead, Widget body) = switch (e.kind) {
      _Kind.submit => (
        'Search for ${e.value}',
        const _LeadIcon(Icons.search),
        Text(
          'Search for "${e.value}"',
          style: bold,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      _Kind.recent => (
        'Recent search ${e.value}',
        const _LeadIcon(Icons.history),
        Text(
          e.value,
          style: bold,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      _Kind.tag => (
        'Hashtag ${e.value}, ${_postsText(e.trend!.postCount.toInt())}',
        const _LeadIcon(Icons.tag),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              e.value,
              style: bold,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              _postsText(e.trend!.postCount.toInt()),
              style: muted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      _Kind.person => (
        // The row's one label: the tick's own node is excluded with the rest.
        [
          e.person!.user.displayName,
          ?verified?.label,
          '@${e.person!.user.handle}',
        ].join(', '),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: ExcludeSemantics(
            child: AppAvatar(
              url: e.person!.user.avatarUrl,
              name: e.person!.user.displayName.isEmpty
                  ? e.person!.user.handle
                  : e.person!.user.displayName,
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The name gives way first; the tick after it stays.
            Row(
              children: [
                Flexible(
                  child: Text(
                    e.person!.user.displayName,
                    style: bold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (verified != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  VerifiedBadge(kind: verified, nameStyle: bold),
                ],
              ],
            ),
            Text(
              '@${e.person!.user.handle}',
              style: muted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    };
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: () => onActivate(e),
      child: Container(
        color: highlighted ? colors.selectedRow : null,
        child: InkWell(
          onTap: () => onActivate(e),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.xxl),
            child: Row(
              children: [
                lead,
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: body,
                  ),
                ),
                if (e.kind == _Kind.recent)
                  IconButton(
                    tooltip: 'Remove ${e.value}',
                    icon: const Icon(Icons.close, size: 20),
                    constraints: const BoxConstraints(
                      minWidth: AppSpacing.minTapTarget,
                      minHeight: AppSpacing.minTapTarget,
                    ),
                    onPressed: () => onRemove(e.value),
                  )
                else
                  const SizedBox(width: AppSpacing.md),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _postsText(int n) =>
      n == 1 ? '1 post' : '${NumberFormat.compact().format(n)} posts';
}

class _LeadIcon extends StatelessWidget {
  const _LeadIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: AppSpacing.xxl + AppSpacing.sm,
    child: ExcludeSemantics(
      child: Icon(
        icon,
        size: AppIconSize.md,
        color: context.appColors.secondaryOnRaised,
      ),
    ),
  );
}
