import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/bubble.dart';
import 'package:bubblelibre/widgets/highlight.dart';
import 'package:bubblelibre/widgets/ruled.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screens/harness.dart' show loadBundledFont;

Future<void> pumpGolden(WidgetTester tester, Widget child, {double height = 200}) async {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: bubbleLibreTheme(),
    home: Scaffold(body: SafeArea(child: child)),
  ));
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('bubble states', (tester) async {
    await pumpGolden(
      tester,
      const Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(spacing: 10, children: [
              Bubble(label: 'A', state: BubbleState.empty),
              Bubble(label: 'B', state: BubbleState.empty),
              Bubble(label: 'C', state: BubbleState.empty),
              Bubble(label: 'D', state: BubbleState.empty),
            ]),
            Row(spacing: 10, children: [
              Bubble(label: 'A', state: BubbleState.filled),
              Bubble(label: 'B', state: BubbleState.empty),
              Bubble(label: 'C', state: BubbleState.faint),
              Bubble(label: 'D', state: BubbleState.empty),
            ]),
            Row(spacing: 10, children: [
              Bubble(label: 'A', state: BubbleState.faint),
              Bubble(label: 'B', state: BubbleState.filled),
              Bubble(label: 'C', state: BubbleState.filled),
              Bubble(label: 'D', state: BubbleState.faint),
            ]),
          ],
        ),
      ),
    );
    await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/bubble_states.png'));
  });

  testWidgets('bubble reports its label and state to screen readers', (tester) async {
    await pumpGolden(tester, const Bubble(label: 'C', state: BubbleState.filled));
    expect(find.bySemanticsLabel(RegExp('C, filled')), findsOneWidget);
  });

  testWidgets('tappable bubble is at least 48 dp', (tester) async {
    await pumpGolden(tester, Center(child: Bubble(label: 'A', state: BubbleState.empty, onTap: () {})));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('ruled rows', (tester) async {
    await pumpGolden(
      tester,
      RuledList(rows: [
        RuledRow(
          icon: Icons.groups_outlined,
          title: const Text('Math Quiz 3'),
          subtitle: const Text('50 questions, Grade 8 Rizal'),
          trailing: const Highlight(child: Text('2 to check')),
          onTap: () {},
        ),
        RuledRow(
          title: const Text('Science unit test'),
          subtitle: const Text('20 questions, not scanned yet'),
          onTap: () {},
        ),
        RuledRow(
          title: const Text('Reading check'),
          subtitle: const Text('10 True/False + 20 A–D'),
          trailing: const Text('84%'),
          onTap: () {},
        ),
      ]),
      height: 260,
    );
    await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/ruled_rows.png'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets('rows are told apart by a tone step on every other row, not by a rule', (tester) async {
    await pumpGolden(
      tester,
      RuledList(rows: [
        for (final n in ['Ana', 'Ben', 'Carla']) RuledRow(title: Text(n)),
      ]),
    );
    final borders = tester.widgetList<Container>(find.byType(Container)).map((c) => c.decoration).whereType<BoxDecoration>();
    expect(borders.where((d) => d.border != null), isEmpty);
    expect(tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)).where((d) => (d.decoration as BoxDecoration).border != null), isEmpty);
    final band = Palette.light.band;
    Color? tone(String n) => tester.widget<Material>(find.ancestor(of: find.text(n), matching: find.byType(Material)).first).color;
    expect(tone('Ben'), band);
    expect(tone('Ana'), isNot(band));
    expect(tone('Carla'), isNot(band));
  });

  testWidgets('each ruled row is one semantics node, title and subtitle together', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpGolden(
      tester,
      RuledList(rows: [
        RuledRow(title: const Text('Ana Reyes'), subtitle: const Text('004217')),
        RuledRow(title: const Text('Ben Cruz'), subtitle: const Text('004218')),
      ]),
    );
    expect(find.bySemanticsLabel(RegExp('Ana Reyes.*004217', dotAll: true)), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Ben Cruz.*004218', dotAll: true)), findsOneWidget);
    // Rows stay separate nodes (a screen reader reads one row at a time).
    expect(find.bySemanticsLabel(RegExp('Ana Reyes.*Ben Cruz', dotAll: true)), findsNothing);
    handle.dispose();
  });
}
