import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/item_scoring_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart';

void main() {
  setUpAll(loadBundledFont);

  /// Opens the How to score sheet on a button; the result lands in [out].
  Future<List<String?>> open(WidgetTester tester, {String current = 'exact', String section = 'exact'}) async {
    final out = <String?>[];
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: bubbleLibreTheme(Brightness.light),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => out.add(await showHowToScoreSheet(context, item: '12', current: current, section: section)),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('the four choices, and a warning on Count each right answer', (tester) async {
    final out = await open(tester);
    expect(find.text('Question 12'), findsOneWidget);
    await tester.tap(find.text('All or nothing'));
    await tester.pumpAndSettle();
    for (final c in selectAllRules.values) {
      expect(find.text(c), findsWidgets);
    }
    await tester.tap(find.text('Count each right answer').last);
    await tester.pumpAndSettle();
    expect(find.text('Shading every letter gets full points.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(out.single, 'partial_right');
  });

  testWidgets('Reset to section shows only when it differs, and puts the section back', (tester) async {
    final out = await open(tester, current: 'partial', section: 'partial_letters');
    await tester.tap(find.text('Reset to section'));
    await tester.pumpAndSettle();
    expect(find.text('Reset to section'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(out.single, 'partial_letters');
  });

  testWidgets('closing keeps the item as it was', (tester) async {
    final out = await open(tester);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(out.single, isNull);
  });

  testWidgets('points stay between 0.5 and 100', (tester) async {
    double? got;
    await tester.pumpWidget(MaterialApp(
        theme: bubbleLibreTheme(Brightness.light),
        home: Scaffold(body: PointsStepper(points: 0.5, onChanged: (v) => got = v))));
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove)).onPressed, isNull);
    await tester.tap(find.byTooltip('More points'));
    expect(got, 1);
  });

  testWidgets('How to score sheet golden', (tester) async {
    await open(tester, current: 'partial_letters');
    await expectLater(find.byType(BottomSheet), matchesGoldenFile('goldens/item_scoring_sheet.png'));
  });
}
