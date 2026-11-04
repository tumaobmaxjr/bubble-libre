import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + .05 : lb + .05) / (la > lb ? lb + .05 : la + .05);
}

void main() {
  // RuledRow merges title and subtitle semantics, which hides subtitle colour from
  // textContrastGuideline, so the text colours are checked directly here.
  for (final (b, p) in [(Brightness.light, Palette.light), (Brightness.dark, Palette.dark)]) {
    test('${b.name} palette reaches WCAG AA', () {
      expect(contrast(p.ink, p.paper), greaterThanOrEqualTo(7));
      expect(contrast(p.muted, p.paper), greaterThanOrEqualTo(4.5));
      expect(contrast(p.red, p.paper), greaterThanOrEqualTo(4.5));
      expect(contrast(p.muted, p.band), greaterThanOrEqualTo(4.5));
      expect(contrast(p.red, p.band), greaterThanOrEqualTo(4.5));
      expect(p.band, isNot(p.paper));
      expect(contrast(p.faint, p.paper), greaterThanOrEqualTo(1.8));
      expect(contrast(p.onNeedsYou, p.needsYou), greaterThanOrEqualTo(4.5));
      expect(bubbleLibreTheme(b).extension<Palette>(), p);
      expect(bubbleLibreTheme(b).textTheme.bodySmall!.color, p.muted);
    });

    test('${b.name} theme: no outlined chips or buttons, a tone step instead', () {
      final t = bubbleLibreTheme(b);
      expect(t.chipTheme.side, BorderSide.none);
      expect(t.chipTheme.backgroundColor, p.soft);
      expect(t.chipTheme.selectedColor, p.ink);
      final unselected = t.chipTheme.labelStyle!.color!;
      expect(WidgetStateProperty.resolveAs(unselected, {}), p.ink);
      expect(WidgetStateProperty.resolveAs(unselected, {WidgetState.selected}), p.paper);
      expect(t.outlinedButtonTheme.style!.side!.resolve({}), BorderSide.none);
      expect(t.outlinedButtonTheme.style!.backgroundColor!.resolve({}), p.soft);
      expect(t.segmentedButtonTheme.style!.side!.resolve({}), BorderSide.none);
    });
  }
}
