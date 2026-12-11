import 'package:bubblelibre/screens/home_shell.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/whats_new.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

class _Pending extends WhatsNewPending {
  @override
  List<ChangeSection> build() => [
        ChangeSection('9.9.9', '', [
          ('Added', ['Something new.'])
        ])
      ];
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets("after an update, What's new shows once and Got it closes it", (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell(), overrides: [whatsNewPendingProvider.overrideWith(_Pending.new)]);
    expect(find.text("What's new in 9.9.9"), findsOneWidget);
    expect(find.text('Something new.'), findsOneWidget);
    expect(find.text('9.9.9'), findsNothing, reason: 'the title already names the one version');
    await tester.tap(find.text('Got it'));
    await settle(tester);
    expect(find.text("What's new in 9.9.9"), findsNothing);
    expect(ProviderScope.containerOf(tester.element(find.byType(HomeShell))).read(whatsNewPendingProvider), isEmpty);
  });

  testWidgets('without an update, Home shows no sheet', (tester) async {
    await pumpScreen(tester, testDb(tester), const HomeShell());
    expect(find.text('Got it'), findsNothing);
  });

  testWidgets('the tab bar switches between Quizzes and Classes', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell());

    expect(find.text('Classes'), findsOneWidget);
    expect(find.text('Quizzes'), findsNWidgets(2)); // the tab and the screen's title
    expect(find.byTooltip('New quiz'), findsOneWidget);

    await tester.tap(find.text('Classes'));
    await settle(tester);
    expect(find.text('Import Excel'), findsOneWidget);
    expect(find.byTooltip('New quiz'), findsNothing);

    await tester.tap(find.text('Quizzes'));
    await settle(tester);
    expect(find.byTooltip('New quiz'), findsOneWidget);
  });

  testWidgets('the current tab is ink in a pill and the others muted, in a 72 high bar', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell());
    Color? colour(String label) => tester.widget<Text>(find.text(label).last).style?.color;

    expect(colour('Quizzes'), Palette.light.ink);
    expect(colour('Classes'), Palette.light.muted);
    expect(tester.getSize(find.byKey(const Key('tab-bar'))).height, 72); // 64 and 8 under the labels
    expect(find.descendant(of: find.byKey(const Key('tab-open')), matching: find.byType(CustomPaint)), findsWidgets); // the Quizzes icon, in the pill
    expect(colour('Scan'), Palette.light.muted); // an action, not a tab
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

  for (final scale in [1.0, 2.0]) {
    testWidgets('the scan disc is round, inside the bar, and its label shares the tabs\' baseline at ${scale}x', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester, testDb(tester), const HomeShell());
      final button = find.byKey(const Key('scan-button'));
      final disc = find.descendant(of: button, matching: find.byType(Material));
      final bar = tester.getRect(find.byKey(const Key('tab-bar')));
      Rect label(String text) =>
          tester.getRect(find.descendant(of: find.byKey(const Key('tab-bar')), matching: find.text(text)));

      expect(tester.getSize(disc), const Size(44, 44));
      expect(tester.getSize(button), const Size(48, 48));
      expect(tester.getRect(disc).top, greaterThanOrEqualTo(bar.top + 1)); // below the hairline
      expect(label('Scan').top - tester.getRect(disc).bottom, closeTo(3, 1));
      for (final tab in ['Quizzes', 'Classes']) {
        expect(label(tab).top, label('Scan').top);
        expect(label(tab).bottom, label('Scan').bottom);
      }
      expect(label('Scan').bottom, lessThanOrEqualTo(bar.bottom - 8));
      expect(tester.takeException(), isNull);
    });
  }
}
