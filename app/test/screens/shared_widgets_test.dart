import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/home_shell.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/app_bottom_bar.dart';
import 'package:bubblelibre/data/quiz_data.dart' show createQuiz;
import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/widgets/highlight.dart';
import 'package:bubblelibre/widgets/paper_switch.dart';
import 'package:bubblelibre/widgets/search_field.dart';
import 'package:bubblelibre/widgets/status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../contrast_test.dart' show contrast;
import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('bottom_bar_on_settings_and_class_screen', (tester) async {
    final db = testDb(tester);
    final id = (await tester.runAsync(() => db.addClassList('Grade 8 Moss')))!;
    for (final screen in [const SettingsScreen(), ClassListScreen(classListId: id)]) {
      await pumpScreen(tester, db, screen);
      expect(find.byKey(const Key('tab-bar')), findsOneWidget);
      expect(find.byKey(const Key('scan-button')), findsOneWidget);
      expect(find.text('Scan'), findsOneWidget);
    }
  });

  testWidgets('a tab on a pushed screen goes back to the first screen with that tab', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const HomeShell());
    await tester.tap(find.text('Classes'));
    await settle(tester);
    expect(find.byKey(const Key('tab-bar')), findsOneWidget);
    final ctx = tester.element(find.byType(HomeShell));
    Navigator.push(ctx, MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    await settle(tester);
    expect(find.text('Settings'), findsWidgets);
    await tester.tap(find.descendant(of: find.byKey(const Key('tab-bar')), matching: find.text('Quizzes')));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(ProviderScope.containerOf(tester.element(find.byType(HomeShell))).read(homeTabProvider), 0);
  });

  for (final b in Brightness.values) {
    testWidgets('text_fields_are_boxed (${b.name}): a 12 radius outline in the muted colour', (tester) async {
      final t = bubbleLibreTheme(b);
      final p = t.extension<Palette>()!;
      final border = t.inputDecorationTheme.enabledBorder as OutlineInputBorder;
      expect(border.borderRadius, BorderRadius.circular(12));
      expect(border.borderSide.color, p.muted);
      expect(contrast(p.muted, p.paper), greaterThanOrEqualTo(3)); // a control boundary
    });

    test('new widgets keep their contrast (${b.name})', () {
      final p = b == Brightness.light ? Palette.light : Palette.dark;
      expect(contrast(p.onNeedsYou, p.needsYou), greaterThanOrEqualTo(4.5)); // ToCheckPill and Highlight words
      expect(contrast(p.ink, p.paper), greaterThanOrEqualTo(7)); // StatusPill words
      expect(contrast(p.muted, p.paper), greaterThanOrEqualTo(4.5)); // muted StatusPill words
      expect(contrast(p.red, p.paper), greaterThanOrEqualTo(4.5)); // No key
      expect(contrast(p.paper, p.ink), greaterThanOrEqualTo(7)); // switch on: paper thumb on ink track
      if (b == Brightness.dark) expect(contrast(p.ink, p.outline), greaterThanOrEqualTo(3)); // switch off: ink thumb on outline track
    });
  }

  test('the scan glyph is readable on the ink disc in both themes', () {
    expect(contrast(Palette.light.needsYou, Palette.light.ink), greaterThanOrEqualTo(7)); // yellow on the light disc
    expect(contrast(Palette.dark.paper, Palette.dark.ink), greaterThanOrEqualTo(7)); // paper on the light disc in dark
  });

  testWidgets('PaperSwitch toggles on a tap and keeps a 48 high target', (tester) async {
    var on = false;
    await tester.pumpWidget(MaterialApp(
      theme: bubbleLibreTheme(),
      home: StatefulBuilder(builder: (context, set) => Scaffold(body: Center(child: PaperSwitch(value: on, onChanged: (v) => set(() => on = v))))),
    ));
    expect(tester.getSize(find.byType(PaperSwitch)).height, 48);
    await tester.tap(find.byType(PaperSwitch));
    await tester.pump(const Duration(milliseconds: 200));
    expect(on, isTrue);
  });

  testWidgets('a Highlight is as wide as its words, even in an Align', (tester) async {
    await pumpScreen(tester, testDb(tester), const Align(alignment: Alignment.centerLeft, child: Highlight(child: Text('needs review'))));
    expect(tester.getSize(find.byType(Highlight)).width, lessThan(200));
    expect(tester.getSize(find.byType(Highlight)).height, 26);
  });

  for (final scale in [1.15, 2.0]) {
    testWidgets('pills keep their words whole at ${scale}x text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(
          tester,
          testDb(tester),
          Column(children: [
            StatusPill('Done', icon: BoardIcons.circleCheck),
            StatusPill('Not started', icon: BoardIcons.dashedCircle, muted: true),
            const ToCheckPill(3, text: '3 to check'),
          ]));
      expect(tester.takeException(), isNull);
      for (final pill in [find.byType(StatusPill).first, find.byType(ToCheckPill)]) {
        final text = tester.getSize(find.descendant(of: pill, matching: find.byType(Text)));
        expect(tester.getSize(pill).height, greaterThanOrEqualTo(text.height), reason: 'the pill grows with its text');
      }
    });

    testWidgets('the bottom bar fits at ${scale}x text, on Home with quizzes and on Settings', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      await tester.runAsync(() => createQuiz(db, {'name': 'Math Quiz 3', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{'type': 'options', 'options': 4, 'count': 10}]}));
      for (final screen in [const HomeShell(), const SettingsScreen()]) {
        await pumpScreen(tester, db, screen);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('scan-button')), findsOneWidget);
      }
    });
  }

  testWidgets('SearchField is one line, searches on enter, and its text starts after the icon', (tester) async {
    await pumpScreen(tester, testDb(tester), const Scaffold(body: Padding(padding: EdgeInsets.all(20), child: SearchField(hint: 'Search', height: 40))));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.maxLines, 1);
    expect(field.textInputAction, TextInputAction.search);
    expect(tester.getSize(find.byType(TextField)).height, greaterThanOrEqualTo(48)); // the tap target
    // board, 40 high: 14 padding + 17 icon + 8 gap = text at 39 from the pill's left edge
    expect(tester.getTopLeft(find.text('Search')).dx - tester.getTopLeft(find.byType(SearchField)).dx, closeTo(39, 1));
  });
}
