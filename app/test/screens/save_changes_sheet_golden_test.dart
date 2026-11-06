import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/widgets/save_changes_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// "Save these changes?" at the board's 390 wide, as on EditQuizConfirm, light, dark and at 2x text.
void main() {
  setUpAll(loadBundledFont);

  final rows = <ChangeRow>[
    (title: 'Pass mark 70% → 75%', note: 'Re-scores the 32 sheets and refreshes their student summaries.', warn: false, icon: BoardIcons.bars),
    (title: 'Classes: Grade 8 Malunggay → Grade 8 Malunggay, Grade 8 Narra', note: 'Scanning for a new class can start right away.', warn: false, icon: BoardIcons.list),
    (title: 'Choices A to D → A to E', note: 'Printed sheets won\'t match. This saves as a new copy.', warn: true, icon: BoardIcons.warning),
  ];

  for (final (name, brightness, scale) in [('', Brightness.light, 1.0), ('_dark', Brightness.dark, 1.0), ('_2x', Brightness.light, 2.0)]) {
    testWidgets('save changes sheet$name', (tester) async {
      final db = testDb(tester);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
        onPressed: () => showSaveChangesSheet(context, quizName: 'Math Quiz 3', sheets: 32, rows: rows, action: 'Save as a new copy'),
        child: const Text('Open'),
      )), brightness: brightness);
      tester.view.physicalSize = const Size(390, 844);
      await tester.tap(find.text('Open'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/save_changes_sheet$name.png'));
    });
  }
}
