import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/primitives/buttons/app_focus_edge.dart';
import 'app_page_transitions.dart';

part 'app_colors.dart';
part 'app_palette.dart';
part 'app_spacing.dart';
part 'app_surface_tokens.dart';
part 'app_typography.dart';

ColorScheme _colorScheme(Brightness brightness) {
  if (brightness == Brightness.light) {
    return const ColorScheme(
      brightness: Brightness.light,
      // tealText, not the bright teal: Material defaults (focus ring, switch,
      // progress, text-button foreground) stay AA on pearl (5.43).
      primary: AppPalette.tealText,
      onPrimary: AppPalette.white,
      primaryContainer: AppPalette.lightContainerHigh,
      onPrimaryContainer: AppPalette.navy,
      // The `.btn.navy`.
      secondary: AppPalette.navy,
      onSecondary: AppPalette.pearl,
      secondaryContainer: AppPalette.lightContainerHigh,
      onSecondaryContainer: AppPalette.navy,
      // Tertiary has no role and stays banned in lib/ (it mirrors primary).
      tertiary: AppPalette.tealText,
      onTertiary: AppPalette.white,
      error: AppPalette.danger,
      onError: AppPalette.white,
      surface: AppPalette.pearl,
      onSurface: AppPalette.navy,
      onSurfaceVariant: AppPalette.mutedOnLight,
      surfaceDim: AppPalette.lightContainerHighest,
      surfaceBright: AppPalette.white,
      surfaceContainerLowest: AppPalette.white,
      surfaceContainerLow: AppPalette.lightContainerLow,
      // Cards and fields.
      surfaceContainer: AppPalette.white,
      surfaceContainerHigh: AppPalette.lightContainerHigh,
      surfaceContainerHighest: AppPalette.lightContainerHighest,
      outline: AppPalette.uiBorderOnLight,
      outlineVariant: AppPalette.hairlineLight,
      shadow: AppPalette.navyDeep,
      scrim: AppPalette.navyDeep,
      inverseSurface: AppPalette.navy,
      onInverseSurface: AppPalette.pearl,
      inversePrimary: AppPalette.tealElectric,
      surfaceTint: Colors.transparent,
    );
  }
  return const ColorScheme(
    brightness: Brightness.dark,
    primary: AppPalette.tealElectric,
    onPrimary: AppPalette.navy,
    primaryContainer: AppPalette.darkContainerHigh,
    onPrimaryContainer: AppPalette.pearl,
    secondary: AppPalette.pearl,
    onSecondary: AppPalette.navy,
    secondaryContainer: AppPalette.darkContainerHigh,
    onSecondaryContainer: AppPalette.pearl,
    tertiary: AppPalette.tealElectric,
    onTertiary: AppPalette.navy,
    // Amendment 1: danger text and icons on dark; fills use dangerFill.
    error: AppPalette.dangerOnDark,
    onError: AppPalette.navy,
    surface: AppPalette.darkSurface,
    onSurface: AppPalette.pearl,
    onSurfaceVariant: AppPalette.mutedOnDark,
    surfaceDim: AppPalette.darkContainerLowest,
    surfaceBright: AppPalette.darkContainerHighest,
    surfaceContainerLowest: AppPalette.darkContainerLowest,
    surfaceContainerLow: AppPalette.darkContainerLow,
    surfaceContainer: AppPalette.darkContainerLow,
    surfaceContainerHigh: AppPalette.darkContainerHigh,
    surfaceContainerHighest: AppPalette.darkContainerHighest,
    outline: AppPalette.uiBorderOnDark,
    outlineVariant: AppPalette.hairlineDark,
    shadow: AppPalette.navyDeep,
    scrim: AppPalette.navyDeep,
    inverseSurface: AppPalette.pearl,
    onInverseSurface: AppPalette.navy,
    inversePrimary: AppPalette.tealText,
    surfaceTint: Colors.transparent,
  );
}

ThemeData buildAppTheme({required Brightness brightness}) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = _colorScheme(brightness);
  final appColors = isDark ? AppColors.dark : AppColors.light;
  final textTheme = buildAppTextTheme().apply(
    bodyColor: colorScheme.onSurface,
    displayColor: colorScheme.onSurface,
  );
  final pillShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.pill),
  );
  final hairline = BorderSide(color: appColors.hairline);
  // Component boundaries (outline buttons, chips) are >= 3:1 (ADR-0033 §4).
  final boundary = BorderSide(
    color: colorScheme.outline,
    width: AppSize.componentBorder,
  );
  // Sheets and menus sit one step above the page in dark; in light they
  // share the pearl page. Dialogs use the page surface (pearl / navy).
  final modalColor = isDark
      ? colorScheme.surfaceContainer
      : colorScheme.surface;
  const tapTarget = Size(AppSpacing.minTapTarget, AppSpacing.minTapTarget);
  // Filled and outlined buttons stretch to their parent's width by default
  // (existing call sites rely on it) and are 48 dp tall.
  const stretchTarget = Size.fromHeight(AppSpacing.minTapTarget);
  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.field),
    side: BorderSide(color: colorScheme.outline),
  );
  OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: color, width: width),
      );
  bool selected(Set<WidgetState> states) =>
      states.contains(WidgetState.selected);
  bool disabled(Set<WidgetState> states) =>
      states.contains(WidgetState.disabled);
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    brightness: brightness,
    // Text outside the text theme defaults to the body family. The text
    // theme's own families win: ThemeData merges it over the defaults.
    fontFamily: AppFonts.body,
    textTheme: textTheme,
    scaffoldBackgroundColor: colorScheme.surface,
    canvasColor: colorScheme.surface,
    // 48 dp targets on every platform (D6): Material's adaptive density and
    // shrink-wrapped targets would make desktop and web controls smaller.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    extensions: [appColors],
    pageTransitionsTheme: appPageTransitionsTheme,
    // Elevation stays 0 everywhere; depth comes only from AppShadows, which
    // the phase 2 primitives paint.
    dividerTheme: DividerThemeData(
      color: appColors.hairline,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colorScheme.surface,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge,
      shape: Border(bottom: hairline),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    // The default FilledButton is the strong (inverse) pill, the `.btn.navy`:
    // navy on light, pearl on dark. The flat teal primary
    // (`AppColors.primaryFill`) is `AppPillButton`.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: stretchTarget,
        shape: pillShape,
        textStyle: textTheme.labelLarge,
        backgroundColor: appColors.strongPillFill,
        foregroundColor: appColors.strongPillLabel,
        disabledBackgroundColor: appColors.disabledPillFill,
        disabledForegroundColor: appColors.disabledPillLabel,
        elevation: 0,
      ).copyWith(backgroundBuilder: AppFocusEdge.button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: stretchTarget,
        shape: pillShape,
        side: boundary,
        textStyle: textTheme.labelLarge,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
      ).copyWith(backgroundBuilder: AppFocusEdge.button),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: tapTarget,
        shape: pillShape,
        textStyle: textTheme.labelLarge,
        foregroundColor: appColors.accentText,
        elevation: 0,
      ).copyWith(backgroundBuilder: AppFocusEdge.button),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style:
          ElevatedButton.styleFrom(
            minimumSize: tapTarget,
            shape: pillShape,
            textStyle: textTheme.labelLarge,
          ).copyWith(
            elevation: const WidgetStatePropertyAll(0),
            backgroundBuilder: AppFocusEdge.button,
          ),
    ),
    // The design draws navy at 6 %; onSurface is navy on light and keeps the
    // hover visible on the navy page (pearl at 6 %).
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: tapTarget,
        hoverColor: colorScheme.onSurface.withValues(alpha: 0.06),
      ).copyWith(backgroundBuilder: AppFocusEdge.button),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const CircleBorder(),
    ),
    // dz.css `.field`: labels above the field, a >= 3:1 boundary, the
    // selected-indicator colour at 2 dp on focus.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colorScheme.surfaceContainer,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.fieldHorizontal,
        vertical: AppSpacing.fieldVertical,
      ),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: fieldBorder(colorScheme.outline),
      enabledBorder: fieldBorder(colorScheme.outline),
      focusedBorder: fieldBorder(appColors.accentText, width: 2),
      errorBorder: fieldBorder(colorScheme.error),
      focusedErrorBorder: fieldBorder(colorScheme.error, width: 2),
      hintStyle: TextStyle(
        color: colorScheme.onSurfaceVariant,
        fontSize: 16,
        fontWeight: AppTypeTokens.weightBody,
      ),
      errorStyle: textTheme.bodySmall?.copyWith(color: colorScheme.error),
      helperStyle: textTheme.bodySmall?.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    ),
    // The look of an `AppFilterPill`, for a chip that can be taken out or
    // carries a picture.
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: appColors.controlBorder),
      backgroundColor: colorScheme.surfaceContainer,
      labelStyle: textTheme.labelMedium?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: AppTypeTokens.weightUi,
      ),
      elevation: 0,
      pressElevation: 0,
    ),
    // The selected glyph is onPrimary on the indicator (selectedIndicator is
    // the primary); the filled icon variant also marks it. Phase 3 restyles.
    navigationBarTheme: NavigationBarThemeData(
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: AppSize.bottomNav,
      indicatorColor: appColors.selectedIndicator,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
      backgroundColor: colorScheme.surface,
      labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: selected(states)
              ? colorScheme.onPrimary
              : colorScheme.onSurface,
          size: AppIconSize.lg,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colorScheme.surface,
      indicatorColor: appColors.selectedIndicator,
      selectedIconTheme: IconThemeData(
        color: colorScheme.onPrimary,
        size: AppIconSize.lg,
      ),
      unselectedIconTheme: IconThemeData(
        color: colorScheme.onSurface,
        size: AppIconSize.lg,
      ),
      // Weight marks the selected label too, not colour alone.
      selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
        fontWeight: AppTypeTokens.weightUi,
      ),
      unselectedLabelTextStyle: textTheme.labelMedium,
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(AppRadius.pill),
      thickness: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? 8
            : 5,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? appColors.text2.withValues(alpha: 0.45)
            : appColors.text2.withValues(alpha: 0.22),
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      scrimColor: appColors.scrim,
      elevation: 0,
      width: AppSize.drawerWidth,
      shape: const RoundedRectangleBorder(),
    ),
    // ThemeData cannot carry a BoxShadow list: AppDialogFrame paints
    // AppShadows.dialog.
    dialogTheme: DialogThemeData(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      barrierColor: appColors.scrim,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    // PopupMenuItem is 48 dp tall by default (kMinInteractiveDimension).
    popupMenuTheme: PopupMenuThemeData(
      color: modalColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: menuShape,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(modalColor),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(minimumSize: tapTarget)
          .copyWith(backgroundBuilder: AppFocusEdge.button),
    ),
    // The drag handle is a 48 dp target.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: modalColor,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: appColors.scrim,
      elevation: 0,
      modalElevation: 0,
      showDragHandle: true,
      // One handle on every sheet: the 40 x 5 pill of `AppSheetHandle`.
      dragHandleColor: appColors.uiBorder,
      dragHandleSize: const Size(40, 5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.card),
        ),
      ),
    ),
    // A navy toast on light, navy2 on the navy page; the action is
    // tealElectric (9.61 on navy, 7.60 on navy2).
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // A swipe to the right dismisses it (not Material's down swipe). The
      // shell's Scaffold lifts it above the floating bar and the button.
      dismissDirection: DismissDirection.startToEnd,
      elevation: 0,
      backgroundColor: isDark
          ? colorScheme.surfaceContainerHigh
          : colorScheme.inverseSurface,
      // M3 defaults assume an inverse-surface snackbar; on the dark surface
      // they fail WCAG AA (F4 M1), so the colours are set explicitly.
      actionTextColor: isDark
          ? appColors.accentText
          : colorScheme.inversePrimary,
      closeIconColor: isDark
          ? colorScheme.onSurfaceVariant
          : colorScheme.onInverseSurface,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: isDark ? colorScheme.onSurface : colorScheme.onInverseSurface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
    ),
    // AppTabBar is restyled in phase 2; this covers Material's TabBar.
    tabBarTheme: TabBarThemeData(
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: appColors.selectedIndicator, width: 3),
      ),
      labelColor: colorScheme.onSurface,
      unselectedLabelColor: colorScheme.onSurfaceVariant,
      dividerColor: appColors.hairline,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states) ? colorScheme.onPrimary : colorScheme.outline;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? appColors.selectedIndicator
            : colorScheme.surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states) ? Colors.transparent : colorScheme.outline;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? appColors.selectedIndicator
            : Colors.transparent;
      }),
      checkColor: WidgetStatePropertyAll(colorScheme.onPrimary),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? const BorderSide(width: 0, color: Colors.transparent)
            : BorderSide(color: colorScheme.outline, width: 2);
      }),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? appColors.selectedIndicator
            : colorScheme.outline;
      }),
    ),
    // dz.css `.count`: navy on light, pearl on dark.
    badgeTheme: BadgeThemeData(
      backgroundColor: appColors.strongPillFill,
      textColor: appColors.strongPillLabel,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colorScheme.primary,
    ),
  );
}

final ThemeData appLightTheme = buildAppTheme(brightness: Brightness.light);
final ThemeData appDarkTheme = buildAppTheme(brightness: Brightness.dark);

/// The photo and video viewers' theme: the dark theme with X's near-black
/// sheets and menus ([AppPhotoPanel.menu]). A sheet opened inside a viewer
/// captures it, so every sheet there (More, Share, Repost, Report...) is
/// black whatever the app theme; outside the viewers sheets follow the
/// user's light or dark theme.
final ThemeData appViewerTheme = _buildAppViewerTheme();

ThemeData _buildAppViewerTheme() {
  final dark = appDarkTheme;
  return dark.copyWith(
    bottomSheetTheme: dark.bottomSheetTheme.copyWith(
      backgroundColor: AppPhotoPanel.menu,
      modalBackgroundColor: AppPhotoPanel.menu,
    ),
    popupMenuTheme: dark.popupMenuTheme.copyWith(color: AppPhotoPanel.menu),
  );
}
