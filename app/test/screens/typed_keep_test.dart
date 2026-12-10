import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/check_screen.dart';
import 'package:bubblelibre/screens/scan_flow.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'scan_helpers.dart';

/// Task 2 of typed scores: a scan never replaces or hides a typed result without the teacher choosing.
void main() {
  setUpAll(loadBundledFont);
  late AppDb db;
  late int quiz, cls, ana;

  ScanOutcome scan() => ScanOutcome(
    templateId: quiz,
    responses: {'student_id': '1', 'q1': 'A'},
    flags: const [],
  );
  Future<List<SheetRow>> rows() => db.sheetsFor(quiz);

  group('scan flow', () {
    setUp(() async {
      db = AppDb.memory();
      quiz = await createQuiz(db, {
        'name': 'Q',
        'paper': 'a4',
        'student_id_digits': 6,
        'sections': [
          {'type': 'options', 'options': 4, 'count': 20},
        ],
      });
      await db.setKey(
        quiz,
        jsonEncode({
          'questions': {
            for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'},
          },
        }),
      );
      cls = await db.addClassList('A');
      ana = await db.addStudent(
        classListId: cls,
        studentId: '1',
        name: 'Ana Reyes',
      );
      await db.setQuizClasses(quiz, [cls]);
      await db.addTypedSheet(
        quizId: quiz,
        classListId: cls,
        studentRowId: ana,
        score: 18,
      );
    });
    tearDown(() => db.close());

    ScanFlow flow() => ScanFlow(db, quizId: quiz, classId: cls);

    test('Keep the scan deletes the typed result and saves the scan', () async {
      final f = flow();
      await f.handle(scan());
      final c = f.card as KeepWhich;
      expect(c.firstName, 'Ana');
      await f.answer(ScanAnswer.replace);
      final saved = await rows();
      expect(saved.map((r) => (r.typed, r.studentRowId)), [(false, ana)]);
      expect(f.card, isA<Saved>());
    });

    test('Keep the typed saves nothing', () async {
      final f = flow();
      await f.handle(scan());
      await f.answer(ScanAnswer.keepFirst);
      expect((await rows()).single.typed, isTrue);
      expect(f.card, isNull);
    });

    test('two scans for the same student: two questions, the second about the first when it was kept', () async {
      final f = flow();
      await f.handle(scan());
      await f.answer(ScanAnswer.replace);
      await f.handle(scan());
      expect(f.card, isA<AlreadyScanned>());
      await f.answer(ScanAnswer.keepFirst);
      // the other way: typed kept, the next scan asks again
      await db.addTypedSheet(
        quizId: quiz,
        classListId: cls,
        studentRowId: ana,
        score: 17,
      );
      await f.handle(scan());
      expect(f.card, isA<KeepWhich>());
      await f.answer(ScanAnswer.keepFirst);
      await f.handle(scan());
      expect(f.card, isA<KeepWhich>());
    });

    test('Pick student on an unmatched scan asks, and Keep the typed leaves it unmatched', () async {
      final f = flow();
      await f.handle(
        ScanOutcome(
          templateId: quiz,
          responses: {'student_id': '', 'q1': 'A'},
          flags: const [],
        ),
      );
      final id = ((f.card as NoStudentId).sheet).row.id;
      await f.answer((await db.studentsIn(cls)).single);
      expect(f.card, isA<KeepWhich>());
      await f.answer(ScanAnswer.keepFirst);
      expect((await rows()).firstWhere((r) => r.id == id).studentRowId, isNull);
      expect(await db.typedResultFor(quiz, ana), isNotNull);
      await f.answer(
        (await db.studentsIn(cls)).single,
      ); // card is gone: nothing happens
    });
  });

  testWidgets(
    'matching an unmatched sheet on the check screen asks; Keep the typed leaves it unmatched',
    (tester) async {
      final tdb = testDb(tester);
      final (q, l) = await seedClassQuiz(tester, tdb);
      final id = (await tester.runAsync(() async {
        final a = (await tdb.studentsIn(l))
            .firstWhere((s) => s.name == 'Ana Reyes');
        await tdb.addTypedSheet(
          quizId: q,
          classListId: l,
          studentRowId: a.id,
          score: 18,
        );
        return tdb.addSheet(
          quizId: q,
          classListId: l,
          responsesJson: jsonEncode({'student_id': '777777', 'q1': 'A'}),
          flagsJson: '[]',
          resolvedJson: '{}',
        );
      }))!;
      await pumpScreen(tester, tdb, CheckScreen(quizId: q, classListId: l));
      await tester.tap(find.text('Reyes, Ana'));
      await settle(tester);
      expect(find.text('Ana has a typed score (18/20).'), findsOneWidget);
      await tester.tap(find.text('Keep the typed score'));
      await settle(tester);
      var sheets = (await tester.runAsync(() => tdb.sheetsFor(q)))!;
      expect(sheets.firstWhere((s) => s.id == id).studentRowId, isNull);
      expect(sheets.where((s) => s.typed), hasLength(1));
      await tester.tap(find.text('Reyes, Ana'));
      await settle(tester);
      await tester.tap(find.text('Keep the scan'));
      await settle(tester);
      sheets = (await tester.runAsync(() => tdb.sheetsFor(q)))!;
      expect(sheets.where((s) => s.typed), isEmpty);
      expect(sheets.single.studentRowId, isNotNull);
    },
  );
}
