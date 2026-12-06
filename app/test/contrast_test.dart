import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + .05 : lb + .05) / (la > lb ? lb + .05 : la + .05);
}

void main() {
  test('the light palette is the canvas\'s', () {
    const p = Palette.light;
    expect(p.paper, const Color(0xFFFBFBF8));
    expect(p.ink, const Color(0xFF1B1E21));
    expect(p.muted, const Color(0xFF5A5F65));
    expect(p.hairline, const Color(0xFFE3E5E1));
    expect(p.outline, const Color(0xFFC9CCD0));
    expect(p.soft, const Color(0xFFF2F3F0));
    expect(p.needsYou, const Color(0xFFFFE14D));
    expect(p.note, const Color(0xFFFDFBEE));
    expect(p.red, const Color(0xFFB3261E));
    expect(p.passed, const Color(0xFF1F6E45));
    expect(p.passedSoft, const Color(0xFFE2F0E6));
    expect(p.dangerSoft, const Color(0xFFFBECEA));
    expect(p.missed, const Color(0xFF9C4600));
    expect(p.missedSoft, const Color(0xFFFBEADB));
    expect(p.excused, const Color(0xFF2C5DA8));
    expect(p.excusedSoft, const Color(0xFFE4ECF8));
    expect(p.exemptSoft, const Color(0xFFECEDEA));
  });

  // RuledRow merges title and subtitle semantics, which hides subtitle colour from
  // textContrastGuideline, so the text colours are checked directly here.
  for (final (b, p) in [(Brightness.light, Palette.light), (Brightness.dark, Palette.dark)]) {
    test('${b.name} palette reaches WCAG AA', () {
      expect(contrast(p.ink, p.paper), greaterThanOrEqualTo(7));
      expect(contrast(p.muted, p.paper), greaterThanOrEqualTo(4.5));
      expect(contrast(p.red, p.paper), greaterThanOrEqualTo(4.5));
      expect(contrast(p.faint, p.paper), greaterThanOrEqualTo(1.8));
      expect(contrast(p.onNeedsYou, p.needsYou), greaterThanOrEqualTo(4.5));
      expect(contrast(p.ink, p.note), greaterThanOrEqualTo(7));
      expect(contrast(p.muted, p.note), greaterThanOrEqualTo(4.5));
      expect(contrast(p.muted, p.soft), greaterThanOrEqualTo(4.5));
      expect(bubbleLibreTheme(b).extension<Palette>(), p);
      expect(bubbleLibreTheme(b).textTheme.bodySmall!.color, p.muted);
    });

    test('${b.name} status colours: words reach AA on paper and on their fill, bar segments 3:1', () {
      for (final (name, fg, fill) in [
        ('passed', p.passed, p.passedSoft),
        ('below', p.red, p.dangerSoft),
        ('missed', p.missed, p.missedSoft),
        ('excused', p.excused, p.excusedSoft),
        ('exempt', p.muted, p.exemptSoft),
      ]) {
        expect(contrast(fg, p.paper), greaterThanOrEqualTo(4.5), reason: '$name on paper');
        expect(contrast(fg, fill), greaterThanOrEqualTo(4.5), reason: '$name on its fill');
      }
      expect(contrast(p.onNeedsYou, p.needsYou), greaterThanOrEqualTo(4.5), reason: 'to check');
      for (final bar in [p.passed, p.red, p.missed]) {
        expect(contrast(bar, p.paper), greaterThanOrEqualTo(3));
      }
    });

  }

  // Task 8 review: on dark, a peach Missed (#F5A55C) read as the salmon Below in the bar. Missed is amber now.
  test('dark bar: Missed is the amber, a hue well apart from Below', () {
    const p = Palette.dark;
    expect(p.missed, const Color(0xFFD99A2B));
    expect(HSVColor.fromColor(p.missed).hue - HSVColor.fromColor(p.red).hue, greaterThanOrEqualTo(30));
  });

  for (final (b, p) in [(Brightness.light, Palette.light), (Brightness.dark, Palette.dark)]) {
    test('${b.name} theme: pill buttons, primary ink and 56 high, secondary a 1 px outline', () {
      final t = bubbleLibreTheme(b);
      final outlined = t.outlinedButtonTheme.style!;
      expect(outlined.side!.resolve({}), BorderSide(color: p.outline));
      expect(outlined.backgroundColor?.resolve({}), anyOf(isNull, Colors.transparent));
      expect(outlined.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
      expect(outlined.shape!.resolve({}), const StadiumBorder());
      final filled = t.filledButtonTheme.style!;
      expect(filled.backgroundColor!.resolve({}), p.ink);
      expect(filled.minimumSize!.resolve({})!.height, 56);
    });
  }
}
