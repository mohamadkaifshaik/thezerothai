import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../display/app_scene.dart';
import '../buttons/app_icon_button.dart';
import '../../../../core/icons/dz_icons.dart';

/// The drawing on top of a List's or a community's page, with Back and
/// [actions] on it. It runs behind the status bar.
class AppPageCover extends StatelessWidget {
  const AppPageCover({
    super.key,
    required this.scene,
    required this.onBack,
    this.actions = const [],
  });

  final AppSceneKind scene;
  final VoidCallback onBack;
  final List<Widget> actions;

  /// The end of the buttons on a cover, for what floats under them.
  static double buttonsEnd(BuildContext context) =>
      MediaQuery.paddingOf(context).top + AppSize.headerRow;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height:
            topInset +
            (constraints.maxWidth < AppBreakpoints.mobile
                ? AppCoverLayout.phone
                : AppCoverLayout.wide),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AppScene(scene),
            Positioned(
              top: topInset + AppProfileLayout.buttonInset,
              left: AppProfileLayout.buttonInset,
              right: AppProfileLayout.buttonInset,
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  AppIconButton.dz(
                    onCover: true,
                    icon: DzIcons.back,
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    onPressed: onBack,
                  ),
                  const Spacer(),
                  ...actions,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
