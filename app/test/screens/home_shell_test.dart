import 'package:bubblelibre/screens/home_shell.dart';
import 'package:bubblelibre/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('the tab bar shows Quizzes, Classes and Settings and switches between them', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell());

    expect(find.text('Classes'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Quizzes'), findsNWidgets(2)); // the tab and the screen's title
    expect(find.byTooltip('New quiz'), findsOneWidget);

    await tester.tap(find.text('Classes'));
    await settle(tester);
    expect(find.text('Import a class from CSV'), findsOneWidget);
    expect(find.byTooltip('New quiz'), findsNothing);

    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('Import a class from CSV'), findsNothing);

    await tester.tap(find.text('Quizzes'));
    await settle(tester);
    expect(find.byTooltip('New quiz'), findsOneWidget);
  });

  testWidgets('the current tab is ink and the others muted, in an 84 high bar', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell());
    Color? colour(String label) => tester.widget<Text>(find.text(label).last).style?.color;

    expect(colour('Quizzes'), Palette.light.ink);
    expect(colour('Classes'), Palette.light.muted);
    expect(tester.getSize(find.byKey(const Key('tab-bar'))).height, 84);
    expect(tester.widget<Text>(find.text('Classes')).style?.fontSize, 11);
    await expectGuidelines(tester);
  });

  testWidgets('a screen reader hears each tab and which one is selected', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell());
    expect(tester.getSemantics(find.text('Quizzes').last), isSemantics(label: 'Quizzes', isButton: true, isSelected: true));
    expect(tester.getSemantics(find.text('Classes')), isSemantics(label: 'Classes', isButton: true, isSelected: false));
    handle.dispose();
  });
}
