import 'package:flutter/material.dart';

// The grading desk: paper, graphite, ruled blue for actions, a highlighter for what needs checking.
const sheetWhite = Color(0xFFFBFBF8);
const graphite = Color(0xFF2E3236);
const ruledBlue = Color(0xFF3D6FB6);
const highlighter = Color(0xFFFFE14D);
const gradingRed = Color(0xFFC0262D);
// Pencil Grey is for non-text marks only: at 3.1:1 on Sheet White it is too light for text.
const pencilGrey = Color(0xFF8A9097);
// Secondary text: a darker pencil that reaches WCAG AA (4.8:1) on Sheet White. Never on the highlighter.
const pencilText = Color(0xFF6A7077);
const ruleLine = Color(0xFFDCE3EC);
const faintMark = Color(0xFFC9CCD0);

const fontFamily = 'Atkinson Hyperlegible Next';

/// A text style in the bundled variable font. The weight is also set on the `wght` axis so the
/// variable font renders it, and figures are tabular so scores and IDs line up.
TextStyle sheetText(double size, {FontWeight weight = FontWeight.w400, Color color = graphite}) =>
    TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color,
      height: 1.3,
    );

ThemeData bubbleLibreTheme() {
  final button = sheetText(16, weight: FontWeight.w700);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const padding = EdgeInsets.all(15);
  const minSize = Size(48, 52);
  return ThemeData(
    useMaterial3: true,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: sheetWhite,
    colorScheme: const ColorScheme.light(
      primary: ruledBlue,
      onPrimary: Colors.white,
      secondary: ruledBlue,
      onSecondary: Colors.white,
      surface: sheetWhite,
      onSurface: graphite,
      onSurfaceVariant: pencilText,
      error: gradingRed,
      onError: Colors.white,
      outline: ruleLine,
      outlineVariant: ruleLine,
    ),
    textTheme: TextTheme(
      headlineSmall: sheetText(24, weight: FontWeight.w800).copyWith(letterSpacing: -0.24),
      titleMedium: sheetText(16, weight: FontWeight.w700),
      bodyLarge: sheetText(15),
      bodyMedium: sheetText(14),
      bodySmall: sheetText(12, color: pencilText),
      labelLarge: button,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: sheetWhite,
      foregroundColor: graphite,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: sheetText(24, weight: FontWeight.w800).copyWith(letterSpacing: -0.24),
    ),
    dividerTheme: const DividerThemeData(color: ruleLine, thickness: 1.5, space: 1.5),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ruledBlue,
        foregroundColor: Colors.white,
        textStyle: button,
        shape: shape,
        padding: padding,
        minimumSize: minSize,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ruledBlue,
        side: const BorderSide(color: ruledBlue, width: 1.5),
        textStyle: button,
        shape: shape,
        padding: padding,
        minimumSize: minSize,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ruledBlue,
        textStyle: sheetText(14, weight: FontWeight.w700),
        minimumSize: const Size(48, 48),
      ),
    ),
  );
}
