import 'package:material_ui/material_ui.dart';

import 'app_back_header.dart';

/// The [AppBackHeader] as a `Scaffold.appBar`, below the status bar.
///
/// Without [onBack] the button pops the route, and is left out when there is
/// nothing to pop.
class AppPageBar extends StatelessWidget implements PreferredSizeWidget {
  const AppPageBar({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.showBack = true,
    this.backTooltip = 'Back',
    this.backIcon,
    this.titleContent,
    this.actions = const [],
    this.busy = false,
  });

  /// A page that closes instead of going back: a cross, spoken as "Close".
  const AppPageBar.close({
    super.key,
    required this.title,
    this.onBack,
    this.actions = const [],
    this.busy = false,
  }) : subtitle = null,
       showBack = true,
       backTooltip = 'Close',
       backIcon = Icons.close,
       titleContent = null;

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final bool showBack;
  final String backTooltip;
  final IconData? backIcon;
  final Widget? titleContent;
  final List<Widget> actions;

  /// The page cannot be left now: the button shows, disabled.
  final bool busy;

  /// The tallest the bar may grow at a large text scale. The Scaffold lays
  /// the page out under the bar's real height.
  @override
  Size get preferredSize => const Size.fromHeight(200);

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final back =
        onBack ?? (canPop ? () => Navigator.of(context).maybePop() : null);
    return SafeArea(
      bottom: false,
      child: AppBackHeader(
        title: title,
        subtitle: subtitle,
        namesRoute: true,
        showBack: showBack && back != null,
        onBack: busy ? null : back,
        backTooltip: backTooltip,
        backIcon: backIcon,
        titleContent: titleContent,
        actions: actions,
      ),
    );
  }
}
