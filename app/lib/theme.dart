import 'package:flutter/material.dart';

/// Colours for the current brightness: read with `context.palette`. Yellow (needsYou) means "needs you" only.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.ink,
    required this.muted,
    required this.rule,
    required this.soft,
    required this.red,
    required this.needsYou,
    required this.onNeedsYou,
  });

  final Color paper, ink, muted, rule, soft, red, needsYou, onNeedsYou;

  static const light = Palette(
    paper: Color(0xFFFBFBF8),
    ink: Color(0xFF22262A),
    muted: Color(0xFF62686E),
    rule: Color(0xFFE4E6E8),
    soft: Color(0xFFECEDEB),
    red: Color(0xFFB3261E),
    needsYou: Color(0xFFFFE14D),
    onNeedsYou: Color(0xFF1A1A1A),
  );

  static const dark = Palette(
    paper: Color(0xFF151718),
    ink: Color(0xFFF2F1EC),
    muted: Color(0xFFA3A7AB),
    rule: Color(0xFF2A2D30),
    soft: Color(0xFF24272A),
    red: Color(0xFFFF8A7A),
    needsYou: Color(0xFFFFE14D),
    onNeedsYou: Color(0xFF1A1A1A),
  );

  /// Non-text marks that must stay visible but quiet (faint bubbles, preview text bars).
  Color get faint => Color.lerp(paper, muted, .45)!;

  /// The small tone step that tells list rows apart, in place of a rule.
  Color get band => Color.lerp(paper, soft, .5)!;

  @override
  Palette copyWith({Color? paper, Color? ink, Color? muted, Color? rule, Color? soft, Color? red, Color? needsYou, Color? onNeedsYou}) =>
      Palette(
        paper: paper ?? this.paper,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        rule: rule ?? this.rule,
        soft: soft ?? this.soft,
        red: red ?? this.red,
        needsYou: needsYou ?? this.needsYou,
        onNeedsYou: onNeedsYou ?? this.onNeedsYou,
      );

  @override
  Palette lerp(Palette? other, double t) => other == null
      ? this
      : Palette(
          paper: Color.lerp(paper, other.paper, t)!,
          ink: Color.lerp(ink, other.ink, t)!,
          muted: Color.lerp(muted, other.muted, t)!,
          rule: Color.lerp(rule, other.rule, t)!,
          soft: Color.lerp(soft, other.soft, t)!,
          red: Color.lerp(red, other.red, t)!,
          needsYou: Color.lerp(needsYou, other.needsYou, t)!,
          onNeedsYou: Color.lerp(onNeedsYou, other.onNeedsYou, t)!,
        );
}

extension PaletteOf on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;
}

/// The camera stays dark in both themes.
const cameraBlack = Color(0xFF0D0F10);

const fontFamily = 'Atkinson Hyperlegible Next';

/// A text style in the bundled variable font. The weight is also set on the `wght` axis so the
/// variable font renders it, and figures are tabular so scores and IDs line up.
TextStyle sheetText(double size, {FontWeight weight = FontWeight.w400, Color? color}) =>
    TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color,
      height: 1.3,
    );

ThemeData bubbleLibreTheme([Brightness brightness = Brightness.light]) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final button = sheetText(16, weight: FontWeight.w700);
  final shape = const StadiumBorder();
  const padding = EdgeInsets.all(15);
  const minSize = Size(48, 54);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: p.paper,
    extensions: [p],
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: p.ink,
      onPrimary: p.paper,
      secondary: p.ink,
      onSecondary: p.paper,
      secondaryContainer: p.soft,
      onSecondaryContainer: p.ink,
      surface: p.paper,
      onSurface: p.ink,
      onSurfaceVariant: p.muted,
      error: p.red,
      onError: p.paper,
      outline: p.muted,
      outlineVariant: p.rule,
    ),
    textTheme: TextTheme(
      headlineSmall: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24),
      titleMedium: sheetText(16, weight: FontWeight.w700, color: p.ink),
      bodyLarge: sheetText(15, color: p.ink),
      bodyMedium: sheetText(14, color: p.ink),
      bodySmall: sheetText(12, color: p.muted),
      labelLarge: button,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.soft,
      selectedColor: p.ink,
      checkmarkColor: p.paper,
      side: BorderSide.none,
      labelStyle: sheetText(15, weight: FontWeight.w700)
          .copyWith(color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? p.paper : p.ink)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.ink,
        foregroundColor: p.paper,
        textStyle: button,
        shape: shape,
        padding: padding,
        minimumSize: minSize,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        backgroundColor: p.soft,
        side: BorderSide.none,
        textStyle: button,
        shape: shape,
        padding: padding,
        minimumSize: minSize,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: p.ink,
        selectedForegroundColor: p.paper,
        side: BorderSide.none,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.ink,
        textStyle: sheetText(14, weight: FontWeight.w700),
        minimumSize: const Size(48, 48),
      ),
    ),
  );
}
