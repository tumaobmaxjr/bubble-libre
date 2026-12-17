import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/item_scoring_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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
          onPressed: () async => out.add(await showHowToScoreSheet(context, title: 'Question 12', current: current, section: section)),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('the four choices are all in view, each with what it means and its own examples', (tester) async {
    final out = await open(tester);
    expect(find.text('Question 12'), findsOneWidget);
    expect(find.text('Examples: 1 point, right answers A and C'), findsOneWidget);
    const points = {
      'All or nothing': ['1 point', '0', '0'],
      'Count each right answer': ['1 point', '0.5', '0.5'],
      'Right answers minus wrong ones': ['1 point', '0.5', '0'],
      'Each letter right or wrong': ['1 point', '0.75', '0.5'],
    };
    expect(selectAllRules.values, points.keys);
    for (final MapEntry(:key, :value) in points.entries) {
      final choice = find.ancestor(of: find.text(key), matching: find.byType(InkWell)).first;
      final texts = tester.widgetList<Text>(find.descendant(of: choice, matching: find.byType(Text))).map((t) => t.data).toList();
      expect(texts.sublist(2), ['Shaded A, C', value[0], 'Shaded A only', value[1], 'Shaded A, B', value[2]], reason: key);
    }
    await tester.ensureVisible(find.text('Count each right answer'));
    await tester.tap(find.text('Count each right answer'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(out.single, 'partial_right');
  });

  testWidgets('a screen reader hears which choice is picked', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, current: 'partial');
    SemanticsNode node(String rule) => tester.getSemantics(find.text(rule));
    expect(node('Right answers minus wrong ones'), isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true));
    expect(node('All or nothing'), isSemantics(isChecked: false, isInMutuallyExclusiveGroup: true, hasTapAction: true));
    handle.dispose();
  });

  testWidgets('large text on a small phone: the sheet scrolls to Done, nothing overflows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final out = await open(tester);
    await tester.ensureVisible(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(out.single, 'exact');
  });

  testWidgets('Reset to section shows only when it differs, and puts the section back', (tester) async {
    final out = await open(tester, current: 'partial', section: 'partial_letters');
    await tester.ensureVisible(find.text('Reset to section'));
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
