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
  test('secondary text reaches WCAG AA on Sheet White', () {
    expect(contrast(pencilText, sheetWhite), greaterThanOrEqualTo(4.5));
    expect(bubbleLibreTheme().textTheme.bodySmall!.color, pencilText);
  });

  test('highlighted text reaches WCAG AA on the highlighter', () {
    expect(contrast(graphite, highlighter), greaterThanOrEqualTo(4.5));
  });
}
