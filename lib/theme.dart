import 'package:material_ui/material_ui.dart';

import 'yard/ink.dart';

/// Two colors only: ink on paper. What matters more is bolder or filled in,
/// never tinted.
ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: ink,
    onPrimary: paper,
    primaryContainer: ink,
    onPrimaryContainer: paper,
    secondary: ink,
    onSecondary: paper,
    secondaryContainer: paper,
    onSecondaryContainer: ink,
    tertiary: ink,
    onTertiary: paper,
    error: ink,
    onError: paper,
    surface: paper,
    onSurface: ink,
    onSurfaceVariant: ink,
    surfaceContainerLowest: paper,
    surfaceContainerLow: paper,
    surfaceContainer: paper,
    surfaceContainerHigh: paper,
    surfaceContainerHighest: paper,
    surfaceTint: Colors.transparent,
    outline: ink,
    outlineVariant: ink,
    inverseSurface: ink,
    onInverseSurface: paper,
    inversePrimary: paper,
    shadow: Colors.transparent,
  );

  // Material's default tracking is too loose for Vietnamese diacritics.
  const tight = TextStyle(letterSpacing: 0);

  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Roboto',
    textTheme: const TextTheme(
      bodyLarge: tight,
      bodyMedium: tight,
      bodySmall: tight,
      titleMedium: tight,
      labelLarge: tight,
    ),
    appBarTheme: const AppBarTheme(
      toolbarHeight: 52,
      centerTitle: false,
      titleSpacing: 16,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        side: BorderSide(color: ink, width: 1.8),
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
    // In a wide window, the button to undo is still near what was touched.
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, width: 380),
    dividerTheme: const DividerThemeData(color: ink, space: 1, thickness: 1),
  );
}
