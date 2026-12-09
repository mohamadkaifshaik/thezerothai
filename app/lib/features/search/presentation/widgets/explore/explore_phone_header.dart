import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/widgets/shell/app_shell_scope.dart';
import '../../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../search/app_search_field.dart';

class ExplorePhoneHeader extends StatelessWidget {
  const ExplorePhoneHeader({
    super.key,
    required this.tabs,
    required this.onSettings,
  });

  final AppTabBar tabs;
  final VoidCallback onSettings;

  static double _searchHeight(BuildContext context) =>
      math.max(44, MediaQuery.textScalerOf(context).scale(15) * 1.2 + 16);

  static double _rowHeight(BuildContext context) =>
      8 + math.max(52, _searchHeight(context) + 8);

  static double heightOf(BuildContext context) =>
      _rowHeight(context) +
      AppTabBar.heightFor(context, style: AppTabBarStyle.zExplore);

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return SliverAppBar(
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      excludeHeaderSemantics: true,
      toolbarHeight: heightOf(context),
      titleSpacing: 0,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      title: MediaQuery(
        data: MediaQuery.of(context),
        child: Column(
          children: [
            SizedBox(
              height: _rowHeight(context),
              child: _ExploreSearchRow(
                searchHeight: _searchHeight(context),
                onSettings: onSettings,
              ),
            ),
            tabs,
          ],
        ),
      ),
    );
  }
}

class _ExploreSearchRow extends StatefulWidget {
  const _ExploreSearchRow({
    required this.searchHeight,
    required this.onSettings,
  });

  final double searchHeight;
  final VoidCallback onSettings;

  @override
  State<_ExploreSearchRow> createState() => _ExploreSearchRowState();
}

class _ExploreSearchRowState extends State<_ExploreSearchRow> {
  static const _duration = Duration(milliseconds: 220);

  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged(bool focused) {
    if (_focused == focused) return;
    setState(() => _focused = focused);
  }

  void _cancel() {
    _focusNode.unfocus();
  }

  double get _targetHeight =>
      math.max(kMinInteractiveDimension, widget.searchHeight);

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : _duration;
    final hasShell = AppShellScope.maybeOf(context) != null;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(_focused ? 12 : 8, 8, _focused ? 12 : 10, 0),
      child: Row(
        children: [
          if (hasShell)
            AnimatedSize(
              duration: duration,
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                duration: duration,
                opacity: _focused ? 0 : 1,
                child: _focused
                    ? const SizedBox.shrink()
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppAvatarButton(size: 40, monogram: 'D0'),
                          SizedBox(width: 6),
                        ],
                      ),
              ),
            ),
          Expanded(
            // The pill is drawn searchHeight tall (44 dp at the default text
            // size) inside a box of at least 48 dp, the field's touch target
            // and semantic bounds; the row's 52 dp leaves room for it.
            child: SizedBox(
              height: _targetHeight,
              child: AppSearchField(
                hintText: 'Search Dzeroth',
                phoneExplore: true,
                focusNode: _focusNode,
                onFocusChanged: _onFocusChanged,
                touchPadding: (_targetHeight - widget.searchHeight) / 2,
              ),
            ),
          ),
          AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: duration,
              child: _focused
                  ? Padding(
                      key: const ValueKey('explore-search-cancel'),
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      // A 44 dp button in a 48 dp target (the theme's
                      // padded tap target size), as tall as the field's.
                      child: TextButton(
                        onPressed: _cancel,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          tapTargetSize: MaterialTapTargetSize.padded,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          foregroundColor: theme.colorScheme.onSurface,
                        ),
                        child: const Text('Cancel'),
                      ),
                    )
                  : Row(
                      key: const ValueKey('explore-settings-action'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Explore settings',
                          onPressed: widget.onSettings,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 48,
                            height: 48,
                          ),
                          icon: const DzIcon(DzIcons.sliders, size: 20),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
