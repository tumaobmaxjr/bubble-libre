import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/edit_quiz_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/screens/new_quiz_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/quiz_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Finder _name() => find.byKey(const ValueKey('quiz-name'));
Finder _pass() => find.byKey(const ValueKey('custom-pass'));
const _more = 'More below';
const _noName = 'Give the quiz a name.';
const _badPass = 'Type a number from 1 to 100.';
const _noClassName = 'Give the class a name.';

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await settle(tester);
}

Future<void> _open(WidgetTester tester, AppDb db, {double height = 640, double width = 360, Brightness brightness = Brightness.light}) async {
  await tester.runAsync(() => db.setPref('paper', 'a4'));
  await pumpScreen(tester, db, NewQuizScreen(today: DateTime(2026, 11, 11)), height: height, width: width, brightness: brightness);
}

Future<void> _badPassMark(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Custom').last);
  await settle(tester);
  await _tap(tester, find.text('Custom').last);
  await tester.enterText(_pass(), '0');
  await settle(tester);
}

ScrollPosition _scroll(WidgetTester tester) => tester.state<ScrollableState>(find.byType(Scrollable).first).position;

Color? _colorOf(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style?.color;

void main() {
  setUpAll(loadBundledFont);

  testWidgets('a fresh New quiz shows no red; a tap on Next marks the empty name, focuses it and saves nothing', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    expect(find.byType(FieldProblem), findsNothing);
    expect(find.textContaining('Fix '), findsNothing);
    expect(_colorOf(tester, 'Quiz name'), Palette.light.muted);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await settle(tester);

    await _tap(tester, find.text('Next: answer key'));
    expect(await tester.runAsync(db.allQuizzes), isEmpty);
    expect(find.text(_noName), findsOneWidget);
    expect(find.text('Fix 1 thing.'), findsOneWidget);
    expect(_colorOf(tester, 'Fix 1 thing.'), Palette.light.red);
    expect(_colorOf(tester, _noName), Palette.light.red);
    expect(_colorOf(tester, 'Quiz name'), Palette.light.muted, reason: 'the label keeps its look: the border and the reason say it');
    expect(find.byIcon(Icons.error_outline), findsNothing);
    expect(tester.widget<EditableText>(find.descendant(of: _name(), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
    expect(tester.getRect(_name()).top, greaterThanOrEqualTo(0));
    expect(tester.getRect(_name()).bottom, lessThan(640));

    await tester.enterText(_name(), 'Math Quiz 4');
    await settle(tester);
    expect(find.byType(FieldProblem), findsNothing);
    expect(find.textContaining('Fix '), findsNothing);
  });

  testWidgets('Save draft with an empty name is a problem too', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await _tap(tester, find.text('Save draft'));
    expect(await tester.runAsync(db.allQuizzes), isEmpty);
    expect(find.text(_noName), findsOneWidget);
  });

  testWidgets('a typed pass mark of 0 is red at once, and the footer only counts both problems after a tap', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await _badPassMark(tester);
    expect(find.text(_badPass), findsOneWidget);
    expect(_colorOf(tester, _badPass), Palette.light.red);
    expect(_colorOf(tester, 'Pass mark'), Palette.light.muted);
    expect(find.text('Any number from 1 to 100'), findsNothing, reason: 'the reason replaces the helper that says the same');
    expect(find.text(_noName), findsNothing); // not until a tap
    expect(find.textContaining('Fix '), findsNothing); // the footer shows its summary, not the problem
    expect(find.textContaining('20 questions'), findsOneWidget);
    await _tap(tester, find.text('Next: answer key'));
    expect(find.text('Fix 2 things.'), findsOneWidget);
    expect(find.text(_noName), findsOneWidget);
    expect(find.text(_badPass), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNothing);
    expect(tester.widget<EditableText>(find.descendant(of: _name(), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
    expect(await tester.runAsync(db.allQuizzes), isEmpty);
  });

  testWidgets('a revealed problem is read with its field, and its line is a live region', (tester) async {
    final handle = tester.ensureSemantics();
    final db = testDb(tester);
    await _open(tester, db, height: 1800);
    await _tap(tester, find.text('Save draft'));
    expect(find.bySemanticsLabel(RegExp('^Quiz name, $_noName')), findsWidgets);
    expect(tester.getSemantics(find.text(_noName)).flagsCollection.isLiveRegion, isTrue);
    handle.dispose();
  });

  testWidgets('a problem inside a closed More options opens it on the tap', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, height: 1800);
    await tester.enterText(_name(), 'Quiz');
    await _tap(tester, find.text('More options'));
    await tester.enterText(find.byKey(const ValueKey('quiz-instructions')), 'x' * 100);
    await _tap(tester, find.text('cut in half'));
    await _tap(tester, find.text('More options'));
    expect(find.byKey(const ValueKey('quiz-instructions')), findsNothing);
    // closed, the problem is not silent: its reason shows under the box
    expect(find.text('Shorten it to 60 characters to fit 2 per page.'), findsOneWidget);
    await _tap(tester, find.text('Next: answer key'));
    expect(find.byKey(const ValueKey('quiz-instructions')), findsOneWidget);
    expect(find.text('Fix 1 thing.'), findsOneWidget);
    expect(find.text('Shorten it to 60 characters to fit 2 per page.'), findsOneWidget); // once, under the note
    expect(await tester.runAsync(db.allQuizzes), isEmpty);
  });

  testWidgets('More below shows on a long form, its tap scrolls, and it hides at the end', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, height: 480); // the sheet sits in More options, so the closed form is a page shorter
    expect(find.text(_more), findsOneWidget);
    expect(tester.widget<Scrollbar>(find.byType(Scrollbar)).thumbVisibility, isTrue);
    final target = find.ancestor(of: find.text(_more), matching: find.byType(InkWell)).first;
    expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
    final page = _scroll(tester).viewportDimension;
    await _tap(tester, find.text(_more));
    expect(_scroll(tester).pixels, closeTo(page * .8, 1));
    _scroll(tester).jumpTo(_scroll(tester).maxScrollExtent);
    await settle(tester);
    expect(find.text(_more), findsNothing);
    _scroll(tester).jumpTo(0);
    await settle(tester);
    expect(find.text(_more), findsOneWidget);
  });

  testWidgets('a short form has no More below', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, height: 2400);
    expect(_scroll(tester).maxScrollExtent, 0);
    expect(find.text(_more), findsNothing);
  });

  testWidgets('More below keeps its words whole at 2x text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = testDb(tester);
    await _open(tester, db);
    expect(find.text(_more), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edit quiz: an emptied name is marked on Save and nothing is written; Cancel still leaves', (tester) async {
    final db = testDb(tester);
    final id = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}]);
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditQuizScreen(quizId: id))),
      child: const Text('Quiz page'),
    )), height: 1800);
    await _tap(tester, find.text('Quiz page'));
    await tester.enterText(_name(), '  ');
    await settle(tester);
    await _tap(tester, find.text('Save changes'));
    expect(find.text(_noName), findsOneWidget);
    expect(find.text('Fix 1 thing.'), findsOneWidget);
    expect((await tester.runAsync(() => db.getQuiz(id)))!.name, 'Math Quiz 3');
    await _tap(tester, find.text('Cancel'));
    expect(find.text('Quiz page'), findsOneWidget);
  });

  testWidgets('New class: a bad colour and an empty name are marked on Create, and no class is made', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewClassScreen(), height: 640);
    await tester.enterText(find.byKey(const ValueKey('class-hex')), '#12');
    await settle(tester);
    expect(find.text('Type a colour like #1F8F8F.'), findsOneWidget); // under the field, not in the footer
    expect(find.textContaining('Fix '), findsNothing); // before a tap the footer shows no problem
    await _tap(tester, find.text('Create class'));
    expect(find.text('Fix 2 things.'), findsOneWidget);
    expect(find.text(_noClassName), findsOneWidget);
    expect(find.text('Type a colour like #1F8F8F.'), findsOneWidget);
    expect(_colorOf(tester, 'Name'), Palette.light.muted);
    expect(_colorOf(tester, 'Colour'), Palette.light.muted);
    expect(await tester.runAsync(db.allClassLists), isEmpty);
  });

  testWidgets('the keyboard Done with problems shows them as a tap does, as the footer hides under the keyboard', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await _badPassMark(tester);
    expect(find.text(_noName), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text(_noName), findsOneWidget);
    expect(tester.widget<EditableText>(find.descendant(of: _name(), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
    expect(tester.getRect(_name()).top, greaterThanOrEqualTo(0));
  });

  testWidgets('New class: an empty name says why, and Type names and Import Excel show it rather than staying grey', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const NewClassScreen(), height: 640);
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000)); // past More below
    await settle(tester);
    await _tap(tester, find.text('Type names'));
    expect(await tester.runAsync(db.allClassLists), isEmpty);
    expect(find.text(_noClassName), findsOneWidget);
    expect(_colorOf(tester, _noClassName), Palette.light.red);
    expect(find.text('Fix 1 thing.'), findsOneWidget);
    expect(find.bySemanticsLabel('Name, $_noClassName'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await settle(tester);
    await _tap(tester, find.text('Import Excel'));
    expect(await tester.runAsync(db.allClassLists), isEmpty);
  });

  for (final (brightness, suffix) in [(Brightness.light, ''), (Brightness.dark, '_dark')]) {
    testWidgets('new_quiz_scroll_cue$suffix', (tester) async {
      final db = testDb(tester);
      await _open(tester, db, width: 390, height: 760, brightness: brightness);
      await tester.enterText(_name(), 'Math Quiz 4');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_scroll_cue$suffix.png'));
    });

    testWidgets('new_quiz_problems$suffix', (tester) async {
      final db = testDb(tester);
      await _open(tester, db, width: 390, height: 760, brightness: brightness);
      await _badPassMark(tester);
      await _tap(tester, find.text('Next: answer key'));
      await expectGuidelines(tester);
      await expectLater(find.byType(NewQuizScreen), matchesGoldenFile('goldens/new_quiz_problems$suffix.png'));
    });

    testWidgets('new_class_problems$suffix', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewClassScreen(), width: 390, height: 760, brightness: brightness);
      await tester.enterText(find.byKey(const ValueKey('class-hex')), '#1F8F');
      await settle(tester);
      await _tap(tester, find.text('Create class'));
      await expectGuidelines(tester);
      await expectLater(find.byType(NewClassScreen), matchesGoldenFile('goldens/new_class_problems$suffix.png'));
    });
  }
}
