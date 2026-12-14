import 'package:bubblelibre/sheet/template.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/item_scoring_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart';

Question _q(String type, {int options = 4}) => Question('q12', '12', type, type == 'multi_select' ? 'multi' : 'single', const ['12'],
    type == 'true_false' ? const ['T', 'F'] : [for (var i = 0; i < options; i++) String.fromCharCode(65 + i)], const [], false);

const ItemScoring _one = (points: 1, scoring: 'exact', alsoAccept: <String>[]);

void main() {
  setUpAll(loadBundledFont);

  /// Opens the sheet on a button; the result lands in [out].
  Future<List<ItemScoring?>> open(WidgetTester tester, Question q, {ItemScoring current = _one, ItemScoring section = _one, Object? answer = 'A'}) async {
    final out = <ItemScoring?>[];
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: bubbleLibreTheme(Brightness.light),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => out.add(await showItemScoringSheet(context, q: q, answer: answer, current: current, section: section)),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('a choose-one item offers Also accept, not How to score', (tester) async {
    await open(tester, _q('options'));
    expect(find.text('Item 12'), findsOneWidget);
    expect(find.text('Points'), findsOneWidget);
    expect(find.text('Also accept'), findsOneWidget);
    expect(find.text('How to score'), findsNothing);
    expect(find.text('Everyone gets the point'), findsOneWidget);
  });

  testWidgets('a select-all item offers How to score, and warns on Count each right answer', (tester) async {
    await open(tester, _q('multi_select'), answer: ['A', 'B']);
    expect(find.text('Also accept'), findsNothing);
    expect(find.text('How to score'), findsOneWidget);
    expect(find.text('Shading every letter gets full points.'), findsNothing);
    await tester.tap(find.text('All or nothing'));
    await tester.pumpAndSettle();
    for (final c in ['Count each right answer', 'Right answers minus wrong ones', 'Each letter right or wrong']) {
      expect(find.text(c), findsWidgets);
    }
    await tester.tap(find.text('Count each right answer').last);
    await tester.pumpAndSettle();
    expect(find.text('Shading every letter gets full points.'), findsOneWidget);
  });

  testWidgets('true or false has neither', (tester) async {
    await open(tester, _q('true_false'), answer: 'T');
    expect(find.text('Also accept'), findsNothing);
    expect(find.text('How to score'), findsNothing);
  });

  testWidgets('the key letter cannot be an extra; another letter can, and Done returns it', (tester) async {
    final out = await open(tester, _q('options'), answer: 'B');
    await tester.tap(find.bySemanticsLabel('Also accept B'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Also accept C'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More points'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect([out.single!.points, out.single!.scoring, out.single!.alsoAccept], [1.5, 'exact', ['C']]);
  });

  testWidgets('Reset to section shows only when overridden and puts the section back', (tester) async {
    final out = await open(tester, _q('multi_select'),
        answer: ['A'], current: (points: 3, scoring: 'partial', alsoAccept: const []), section: (points: 2, scoring: 'partial_letters', alsoAccept: const []));
    await tester.tap(find.text('Reset to section'));
    await tester.pumpAndSettle();
    expect(find.text('Reset to section'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect([out.single!.points, out.single!.scoring, out.single!.alsoAccept], [2, 'partial_letters', <String>[]]);
  });

  testWidgets('Everyone and the close button', (tester) async {
    final out = await open(tester, _q('options'));
    await tester.tap(find.text('Everyone gets the point'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(out.single, isNull, reason: 'closing keeps the item as it was');
  });

  testWidgets('points stay between 0.5 and 100', (tester) async {
    await open(tester, _q('options'), current: (points: 0.5, scoring: 'exact', alsoAccept: const []));
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove)).onPressed, isNull);
  });

  testWidgets('item sheet golden', (tester) async {
    await open(tester, _q('multi_select'), answer: ['A', 'B'], current: (points: 2, scoring: 'partial_letters', alsoAccept: const []));
    await expectLater(find.byType(BottomSheet), matchesGoldenFile('goldens/item_scoring_sheet.png'));
  });
}
