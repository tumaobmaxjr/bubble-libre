import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/scan_screen.dart';
import 'package:bubblelibre/widgets/scan_cards.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

void main() {
  setUpAll(loadBundledFont);

  const copy = {
    ScanReason.bent: ('Lay the sheet flat on a table', 'The sheet looked bent or blurry. Smooth it out and hold the phone still.'),
    ScanReason.corners: ('Show all four corner squares', "One was hidden or didn't line up. Keep fingers and other sheets off the corners."),
    ScanReason.unclear: ('Tilt the sheet or move the lamp', 'Shine or glare hid the marks. Use even light, with no shadow on the sheet.'),
    ScanReason.noSheet: ('Fit the whole sheet in the frame', 'No corner squares were found. Move back until all four show.'),
    ScanReason.twoSheets: ('Show one sheet at a time', 'The corner squares came from more than one sheet.'),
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
