// The stricter X and tick bar (the owner's call, ADR-0005 2026-12-07): the same cases as scan.py's
// test_stroke_bar_is_the_stricter_one, so both engines turn the same marks unsure.
import 'package:bubblelibre/engine/phone/read.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final th = Thresholds(empty: 0.05, filled: 0.8, ghost: 0.1, low: 0.2, high: 0.5);
  for (final (quarter, lightest, unsure) in [(0.53, 0.5, true), (0.5, 0.33, true), (0.57, 0.5, false)]) {
    test('quarter $quarter, lightest sector $lightest: unsure $unsure', () {
      final sectors = [for (var k = 0; k < 12; k++) lightest + (1 - lightest) * k / 11];
      final out = solidMarks({'q': [[0.7]]}, {'q': [[quarter]]}, {'q': [[1.0]]}, {'q': [[sectors]]}, th)['q']![0][0];
      expect(out, unsure ? (th.low + th.high) / 2 : 0.7);
    });
  }
  // pencil shine (ADR-0005 2026-12-09): the same cases as test_sheen.py's test_light_middle_is_shine_not_a_stroke
  final sectors = [for (var k = 0; k < 12; k++) 0.5 + 0.5 * k / 11];
  for (final (middle, unsure) in [(0.5, false), (0.12, false), (0.09, true), (0.9, true)]) {
    test('middle $middle: unsure $unsure', () {
      final out =
          solidMarks({'q': [[0.7]]}, {'q': [[0.3]]}, {'q': [[1.0]]}, {'q': [[sectors]]}, th, {'q': [[middle]]})['q']![0][0];
      expect(out, unsure ? (th.low + th.high) / 2 : 0.7);
    });
  }
}
