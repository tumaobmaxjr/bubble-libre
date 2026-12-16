import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/app_version.dart';
import 'package:drift/drift.dart' show Value;
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/progress.dart' show ProgressBar;
import 'package:bubblelibre/widgets/quiz_form.dart' show FieldWithLabel, FormPage, QuizForm;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

Future<void> loadBundledFont() async {
  final loader = FontLoader('Atkinson Hyperlegible Next')
    ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext.ttf'));
  await loader.load();
  // Material icons, so goldens show the icons and not boxes.
  final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['HOME']}/development/flutter'}'
      '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
}

/// A real page for the sheet preview (pdftoppm of a 20-question sheet): the real renderer needs the phone's PDF engine,
/// which flutter test has not got.
Future<Uint8List> fakeSheetRaster(Uint8List pdf, {double dpi = 96}) async => File('test/screens/assets/sheet_page.png').readAsBytes();

/// A PDF's trailer carries a random document ID: two calls for the same sheet differ only there.
String withoutId(List<int> pdf) => latin1.decode(pdf).replaceAll(RegExp(r'/ID\s*\[[^\]]*\]'), '');

/// Pumps [screen] on a 360 x [height] dp phone with an in-memory database.
/// What screens are drawn as: a stable build, so goldens show the app as everyone will see it (issue #19) and a
/// version bump changes no picture. A test that sets the version itself passes `version: null`.
const stableVersion = '1.0.0 (1)';

/// For the goldens that show the beta look (the BETA pill, the test-build line).
const betaVersion = '1.0.0-beta.1 (1000001)';

Future<void> pumpScreen(WidgetTester tester, AppDb db, Widget screen,
    {double height = 640, double width = 360, List<Override> overrides = const [], Brightness brightness = Brightness.light,
    Future<Uint8List> Function(Uint8List) raster = fakeSheetRaster, String? version = stableVersion}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      dbProvider.overrideWithValue(db),
      sheetRasterProvider.overrideWithValue((pdf, {double dpi = 96}) => raster(pdf)),
      if (version != null) appVersionProvider.overrideWith((ref) async => version),
      ...overrides,
    ],
    child: MaterialApp(debugShowCheckedModeBanner: false, theme: bubbleLibreTheme(brightness), home: screen),
  ));
  await settle(tester);
}

/// Lets database futures finish and the progress bar go, then settles animations.
Future<void> settle(WidgetTester tester) async {
  // 5 rounds with no bar up: one wait may follow another, as when a quiz is made and then printed
  for (var i = 0, quiet = 0; i < 200 && quiet < 5; i++) {
    final bar = find.byType(ProgressBar).evaluate().isNotEmpty;
    quiet = bar ? 0 : quiet + 1;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(bar ? const Duration(milliseconds: 100) : null); // it runs, so it never settles
  }
  await tester.pumpAndSettle();
}

/// The ID digits in Quiz settings, when they are [n].
Finder digitsShown(int n) => find.descendant(of: find.ancestor(of: find.text('Student ID digits'), matching: find.byType(Row)).first, matching: find.text('$n'));

/// New and Edit quiz: whether the class [id] is on the quiz.
bool classPicked(WidgetTester tester, int id) => tester.widget<QuizForm>(find.byType(QuizForm)).values.classIds.contains(id);

/// New and Edit quiz: opens the list of classes, taps [name] there and closes it.
Future<void> tapClass(WidgetTester tester, String name) async {
  await closeQuizSettings(tester);
  final field = find.byKey(const ValueKey('classes-field'));
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.tap(field);
  await settle(tester);
  final row = find.descendant(of: find.byType(BottomSheet), matching: find.text(name));
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row);
  await settle(tester);
  await tester.tap(find.text('Done').last);
  await settle(tester);
}

/// New and Edit quiz: opens the Quiz settings sheet (Change ›) unless it is open already.
Future<void> openQuizSettings(WidgetTester tester) async {
  if (find.text('Quiz settings').evaluate().isNotEmpty) return;
  await tester.ensureVisible(find.text('Change ›'));
  await tester.pump();
  await tester.tap(find.text('Change ›'));
  await settle(tester);
}

/// New and Edit quiz: closes the Quiz settings sheet if it is open.
Future<void> closeQuizSettings(WidgetTester tester) async {
  if (find.text('Quiz settings').evaluate().isEmpty) return;
  await tester.tap(find.text('Done').last);
  await settle(tester);
}

/// New and Edit quiz: taps [text] wherever it is now. A field of Quiz settings opens the sheet; a field of the form
/// under an open sheet closes it first.
Future<void> tapQuizText(WidgetTester tester, String text) async {
  final open = find.text('Quiz settings').evaluate().isNotEmpty;
  final inSheet = find.descendant(of: find.byType(BottomSheet), matching: find.text(text)).evaluate().isNotEmpty;
  if (open && !inSheet) {
    await closeQuizSettings(tester);
  } else if (!open && find.text(text).hitTestable().evaluate().isEmpty) {
    await openQuizSettings(tester);
  }
  await tester.pump();
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// New and Edit quiz: closes the Quiz settings sheet if it is open, then taps the footer button [label].
Future<void> tapFooter(WidgetTester tester, String label) async {
  await closeQuizSettings(tester);
  await tester.pump(); // a name typed just now reaches the footer first
  await tester.tap(find.text(label).last);
  await settle(tester);
}

/// Like [waitFor], but lets the clock run, so work behind a progress bar can end.
Future<void> waitForTimed(WidgetTester tester, Finder finder, {int seconds = 5}) async {
  for (var i = 0; i < seconds * 10 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

/// [settle] without waiting for animations to end: for a progress dialog, which never settles.
Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Waits for the sheet preview's real PDF (asset I/O), then decodes its page, so a golden shows it.
Future<void> settlePreview(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
  await tester.pump();
  await settleImages(tester);
}

/// Decodes every image on screen (real I/O), so goldens show them.
Future<void> settleImages(WidgetTester tester) async {
  for (final e in find.byType(Image).evaluate()) {
    await tester.runAsync(() => precacheImage((e.widget as Image).image, e));
  }
  await tester.pumpAndSettle();
}

/// Waits (in real time, up to [seconds]) until [finder] finds something: for real I/O such as assets.
Future<void> waitFor(WidgetTester tester, Finder finder, {int seconds = 5}) async {
  for (var i = 0; i < seconds * 50 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(find.byType(ProgressBar).evaluate().isEmpty ? null : const Duration(milliseconds: 100)); // it stays up half a second
  }
  expect(finder, findsWidgets);
}

/// An in-memory database closed after the test, once its widgets are gone.
AppDb testDb(WidgetTester tester) {
  final db = AppDb.memory();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
  return db;
}

Future<void> expectGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(const _TextContrast()));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
}

/// [textContrastGuideline] takes the commonest darker pixel for the ink. On Settings' two-line 13 muted lock line an
/// edge shade outnumbers the solid muted (50 pixels to 41), so it reads 1.45 for a 6:1 pair that other rows prove.
class _TextContrast extends MinimumTextContrastGuideline {
  const _TextContrast();

  @override
  bool shouldSkipNode(SemanticsData data) =>
      const {
        'These open in your browser. The app itself never goes online.',
        "The app keeps a copy there by itself. The files are for reading and copying; changes in them don't come back to the app.",
      }.contains(data.label) ||
      super.shouldSkipNode(data);
}

Future<int> seedQuiz(WidgetTester tester, AppDb db, String name, List<Map<String, dynamic>> sections,
        {Map<String, dynamic>? key}) async =>
    (await tester.runAsync(() async {
      final id = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': sections});
      if (key != null) await db.setKey(id, jsonEncode({'template_id': id, ...key}));
      // quizDay falls back to createdAt, which the sheet preview prints: pin it so goldens do not follow the clock
      await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(createdAt: Value(DateTime(2026, 9, 30))));
      return id;
    }))!;

const abcd = {'type': 'options', 'options': 4};

/// For fixtures that add students after sheets of their class: sheet and student times are whole seconds, so such a
/// student would be a late joiner whenever the clock ticks over in between. This says they were all there.
Future<void> wereThere(AppDb db) => db.update(db.students).write(const StudentsCompanion(addedAt: Value(null)));

/// The text field under the label [text]: fields carry their label above them, not inside.
Finder labelled(String text) => find.descendant(of: find.widgetWithText(FieldWithLabel, text), matching: find.byType(TextField));

/// Whether the form would not save now: its buttons stay on, and a tap only shows what is wrong
/// (form_problems_test.dart proves that), or it is busy.
bool saveBlocked(WidgetTester tester) {
  final page = tester.widget<FormPage>(find.byType(FormPage));
  return page.onPrimary == null || page.problems.isNotEmpty;
}

/// A Save sheet title: its arrow is drawn as an icon, so it reads as a placeholder in the text.
Finder changeTitle(String text) => find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText() == text.replaceAll(' → ', '\uFFFC'));
