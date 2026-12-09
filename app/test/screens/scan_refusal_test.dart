import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/widgets/scan_cards.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  const copy = {
    ScanReason.bent: ('Lay the sheet flat', 'Smooth it out and hold still.'),
    ScanReason.corners: ('Show all 4 corners', "Keep fingers off the corners."),
    ScanReason.unclear: ('Too much glare', 'Move away from the light.'),
    ScanReason.noSheet: ('Fit the whole sheet', 'Move back a little.'),
    ScanReason.twoSheets: ('One sheet at a time', 'Move the other sheets away.'),
    ScanReason.other: ("Can't read this sheet", cantReadText),
  };

  test('every reason has copy', () {
    for (final r in ScanReason.values) {
      expect(refusalCopy(r), copy[r], reason: '$r');
    }
    expect(MarkerFit('x').reason, ScanReason.corners);
  });

  for (final MapEntry(key: reason, value: (title, line)) in copy.entries) {
    testWidgets('the card for ${reason.name}', (tester) async {
      final db = testDb(tester);
      final (quiz, list) = await seedClassQuiz(tester, db);
      await pumpScreen(tester, db, ScanScreen(quizId: quiz, classListId: list),
          overrides: scanOverrides([() => throw ScanFailure('for developers', reason)]));
      await tester.tap(find.byTooltip('Take the photo now'));
      await settle(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.text(line), findsOneWidget);
      expect(find.text('Retake'), findsOneWidget);
      expect(find.textContaining('for developers'), findsNothing);
    });
  }
}
