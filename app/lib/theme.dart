import 'package:flutter/material.dart';

import 'widgets/board_icons.dart';

/// Colours for the current brightness: read with `context.palette`. Yellow (needsYou) means "needs you" only,
/// with one exception: the Scan button's glyph, as the canvas draws it (classes D22).
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.ink,
    required this.muted,
    required this.hairline,
    required this.outline,
    required this.soft,
    required this.red,
    required this.needsYou,
    required this.onNeedsYou,
    required this.note,
  });

  final Color paper, ink, muted, hairline, outline, soft, red, needsYou, onNeedsYou, note;

  static const light = Palette(
    paper: Color(0xFFFBFBF8),
    ink: Color(0xFF1B1E21),
    muted: Color(0xFF5A5F65),
    hairline: Color(0xFFE3E5E1),
    outline: Color(0xFFC9CCD0),
    soft: Color(0xFFF2F3F0),
    red: Color(0xFFB3261E),
    needsYou: Color(0xFFFFE14D),
    onNeedsYou: Color(0xFF1B1E21),
    note: Color(0xFFFDFBEE),
  );

  static const dark = Palette(
    paper: Color(0xFF151718),
    ink: Color(0xFFF2F1EC),
    muted: Color(0xFFA3A7AB),
    hairline: Color(0xFF2A2D30),
    outline: Color(0xFF45494D),
    soft: Color(0xFF24272A),
    red: Color(0xFFFF8A7A),
    needsYou: Color(0xFFFFE14D),
    onNeedsYou: Color(0xFF1B1E21),
    note: Color(0xFF2A2716),
  );

  /// Non-text marks that must stay visible but quiet (faint bubbles, preview text bars).
  Color get faint => Color.lerp(paper, muted, .45)!;

  @override
  Palette copyWith({Color? paper, Color? ink, Color? muted, Color? hairline, Color? outline, Color? soft, Color? red, Color? needsYou, Color? onNeedsYou, Color? note}) =>
      Palette(
        paper: paper ?? this.paper,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        hairline: hairline ?? this.hairline,
        outline: outline ?? this.outline,
        soft: soft ?? this.soft,
        red: red ?? this.red,
        needsYou: needsYou ?? this.needsYou,
        onNeedsYou: onNeedsYou ?? this.onNeedsYou,
        note: note ?? this.note,
      );

  @override
  Palette lerp(Palette? other, double t) => other == null
      ? this
      : Palette(
          paper: Color.lerp(paper, other.paper, t)!,
          ink: Color.lerp(ink, other.ink, t)!,
          muted: Color.lerp(muted, other.muted, t)!,
          hairline: Color.lerp(hairline, other.hairline, t)!,
          outline: Color.lerp(outline, other.outline, t)!,
          soft: Color.lerp(soft, other.soft, t)!,
          red: Color.lerp(red, other.red, t)!,
          needsYou: Color.lerp(needsYou, other.needsYou, t)!,
          onNeedsYou: Color.lerp(onNeedsYou, other.onNeedsYou, t)!,
          note: Color.lerp(note, other.note, t)!,
        );
}

extension PaletteOf on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;

  /// The Scan button's glyph: yellow on the light theme's ink disc; paper on the dark one, where yellow would read 1.15:1.
  Color get scanGlyph => Theme.of(this).brightness == Brightness.light ? palette.needsYou : palette.paper;
}

/// The camera stays dark in both themes.
const cameraBlack = Color(0xFF0E1012);

/// Side margin of every page, as the canvas draws it.
const gutter = 20.0;

const fontFamily = 'Atkinson Hyperlegible Next';

/// A text style in the bundled variable font. The weight is also set on the `wght` axis so the
/// variable font renders it. Titles and names (17 and up) have proportional figures, as the boards do; smaller
/// text keeps tabular ones, so counts and IDs line up and thin digits stay legible. Pass [tabular] to choose.
/// shortcut: the 17 cut-off stands in for "score columns only" (exam R11), because proportional digits at 13 to 15
/// fail the text-contrast guideline tests; revisit when those screens are redone.
TextStyle sheetText(double size, {FontWeight weight = FontWeight.w400, Color? color, bool? tabular}) =>
    TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      fontFeatures: (tabular ?? size < 17) ? const [FontFeature.tabularFigures()] : null,
      color: color,
      height: 1.3,
    );

/// A page's big title: 30/800, -0.02em.
TextStyle pageTitle(Color color) => sheetText(30, weight: FontWeight.w800, color: color).copyWith(letterSpacing: -0.6, height: 1.15);

/// A bottom sheet's title: 23/800, -0.01em.
TextStyle sheetTitle(Color color) => sheetText(23, weight: FontWeight.w800, color: color).copyWith(letterSpacing: -0.23, height: 1.15);

ThemeData bubbleLibreTheme([Brightness brightness = Brightness.light]) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final button = sheetText(16, weight: FontWeight.w700);
  final shape = const StadiumBorder();
  const padding = EdgeInsets.all(15);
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
      outlineVariant: p.hairline,
    ),
    // Boxed fields with a label above (the screens add a FieldLabel), outline #5A5F65 per classes D21.
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: sheetText(17, color: p.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.muted)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.muted)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.ink, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.red)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.red, width: 2)),
    ),
    // The back button is the board's bare chevron.
    actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (_) => BoardIcons.chevronLeft()),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: p.ink)),
    textTheme: TextTheme(
      headlineSmall: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24),
      titleMedium: sheetText(17, weight: FontWeight.w700, color: p.ink),
      bodyLarge: sheetText(15, color: p.ink),
      bodyMedium: sheetText(14, color: p.ink),
      bodySmall: sheetText(13, color: p.muted),
      labelLarge: button,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24),
      leadingWidth: 72, // centres the 48 back button 36 from the edge, as the boards do
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      // the handle is drawn by showPaperSheet: 12 above, 4 high, 14 below
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.ink,
        foregroundColor: p.paper,
        textStyle: button,
        shape: shape,
        padding: padding,
        minimumSize: const Size(48, 56),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        side: BorderSide(color: p.outline),
        textStyle: button,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        minimumSize: const Size(48, 48),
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
