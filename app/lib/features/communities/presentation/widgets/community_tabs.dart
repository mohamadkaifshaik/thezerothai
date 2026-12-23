import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';

/// The communities pages' tab bar (Communities, CommunityMembers): the
/// shared [AppTabBar] in the Notifications look, which scrolls rather than
/// ellipsize a label.
class CommunityTabBar extends StatelessWidget {
  const CommunityTabBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    required this.semanticLabel,
    this.controller,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final String semanticLabel;
  final TabController? controller;

  @override
  Widget build(BuildContext context) => AppTabBar(
    style: AppTabBarStyle.zNotifications,
    controller: controller,
    tabs: [for (final l in labels) AppTab(label: l)],
    selectedIndex: selectedIndex,
    semanticLabel: semanticLabel,
    onChanged: onChanged,
  );
}
