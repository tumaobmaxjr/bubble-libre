import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart';

/// Board StatusColours: the nine chips, to compare with the canvas.
void main() {
  setUpAll(loadBundledFont);

  for (final b in Brightness.values) {
    testWidgets('the nine status chips (${b.name})', (tester) async {
      await pumpScreen(
          tester,
          testDb(tester),
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                for (final s in Status.values) StatusChip(s),
                const StatusChip(Status.notScanned, text: 'Not started'),
                const StatusChip(Status.toCheck, text: '1 to check'),
              ]),
            ),
          ),
          height: 480,
          brightness: b);
      // colour is never the only sign: every chip says its word
      for (final word in ['Passed', 'Below', 'Missed', 'Excused', 'Exempt', 'To check', 'Done', 'Not on the list yet', 'Not scanned', 'Not started']) {
        expect(find.text(word), findsOneWidget);
      }
      await expectGuidelines(tester);
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/status_chips${b == Brightness.dark ? '_dark' : ''}.png'));
    });
  }
}
