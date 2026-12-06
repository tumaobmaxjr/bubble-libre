import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart' show wereThere;

QuizSummary q(int id, {DateTime? date, DateTime? created, DateTime? printed, String? key, List<SheetView> sheets = const [], latestClass, List<ClassProgress> classes = const []}) =>
    QuizSummary(Quiz(id: id, name: 'Q$id', templateJson: '{}', keyJson: key, printedAt: printed, quizDate: date, createdAt: created, passPercent: 70), 0, const [], sheets,
        latestClass: latestClass, classes: classes);

void main() {
  final today = DateTime(2026, 11, 4);

  SheetView sheet(int quizId) => SheetView(
      SheetRow(id: quizId, quizId: quizId, classListId: 1, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}', createdAt: today), null, null);

  test('homeSections: a quiz with a sheet is Marked, one with none is Coming up, whatever the date', () {
    final scannedToday = q(1, date: today, sheets: [sheet(1)]);
    final scannedLater = q(2, date: DateTime(2026, 11, 10), sheets: [sheet(2)]);
    final pastUnscanned = q(3, date: DateTime(2026, 10, 28));
    final s = homeSections([scannedToday, pastUnscanned, scannedLater], ListOrder.date, false);
    expect(s.comingUp.map((x) => x.quiz.id), [3]);
    expect(s.done.map((x) => x.quiz.id), [1, 2]); // Date, soonest first: Marked was newest first before the order was chosen
  });

  test('homeSections by Date, up: both sections soonest first, undated last', () {
    final s = homeSections([
      q(1),
      q(2, date: DateTime(2026, 11, 10, 9)),
      q(3, date: DateTime(2026, 10, 28)),
      q(4, date: DateTime(2026, 11, 4, 23, 59)),
      q(5, sheets: [sheet(5)]),
      q(6, date: DateTime(2026, 10, 1), sheets: [sheet(6)]),
      q(7, date: DateTime(2026, 11, 1), sheets: [sheet(7)]),
    ], ListOrder.date, false);
    expect(s.comingUp.map((x) => x.quiz.id), [3, 4, 2, 1]);
    expect(s.done.map((x) => x.quiz.id), [6, 7, 5]); // soonest first in both, undated last
  });

  test('same-day quizzes keep the order they were made in, whatever their random ids', () {
    final day = DateTime(2026, 11, 4), t0 = DateTime(2026, 11, 4, 10);
    // made 1 to 4, with ids that do not run that way
    QuizSummary made(int n, int id, {bool scanned = false}) =>
        q(id, date: day, created: t0.add(Duration(minutes: n)), sheets: scanned ? [sheet(id)] : const []);
    List<int> order(Iterable<QuizSummary> l) => [for (final s in l) s.quiz.id];
    final all = [made(1, 40000), made(2, 300), made(3, 21000), made(4, 9000)];
    expect(order(homeSections(all, ListOrder.date, false).comingUp), [40000, 300, 21000, 9000]); // oldest made first
    final scanned = [made(1, 40000, scanned: true), made(2, 300, scanned: true), made(3, 21000, scanned: true), made(4, 9000, scanned: true)];
    expect(order(homeSections(scanned, ListOrder.date, false).done), [40000, 300, 21000, 9000]); // Date up: oldest made first too
  });

  group('homeSections order', () {
    DateTime t(int day) => DateTime(2026, 11, day, 9);
    QuizSummary c(int id, String name, {DateTime? changed, DateTime? created, DateTime? date, bool scanned = false}) => QuizSummary(
        Quiz(id: id, name: name, templateJson: '{}', createdAt: created, quizDate: date, changedAt: changed, passPercent: 70),
        0, const [], scanned ? [sheet(id)] : const [], classes: const []);
    List<int> ids(Iterable<QuizSummary> l) => [for (final s in l) s.quiz.id];

    test('Changed, down: newest change first, never-changed last, ties newest made first', () {
      final all = [
        c(1, 'A', changed: t(2), created: t(1)),
        c(2, 'B', changed: t(5), created: t(1)),
        c(3, 'C', created: t(3)), // never changed
        c(4, 'D', changed: t(2), created: t(2)), // same second as 1, made later
        c(5, 'E', created: t(1)),
      ];
      expect(ids(homeSections(all, ListOrder.changed, true).comingUp), [2, 4, 1, 3, 5]);
      expect(ids(homeSections(all, ListOrder.changed, false).comingUp), [5, 3, 1, 4, 2]); // up: the exact reverse
    });

    test('Name, up: A to Z by foldName, so Ángel sorts with A; down is Z to A', () {
      final all = [c(1, 'zoe'), c(2, 'Ángel'), c(3, 'Ben'), c(4, 'ana')];
      expect(ids(homeSections(all, ListOrder.name, false).comingUp), [4, 2, 3, 1]);
      expect(ids(homeSections(all, ListOrder.name, true).comingUp), [1, 3, 2, 4]);
    });

    test('Date: soonest first up, latest first down, undated last both ways', () {
      final all = [c(1, 'A', date: t(9)), c(2, 'B'), c(3, 'C', date: t(2)), c(4, 'D', date: t(5))];
      expect(ids(homeSections(all, ListOrder.date, false).comingUp), [3, 4, 1, 2]);
      expect(ids(homeSections(all, ListOrder.date, true).comingUp), [1, 4, 3, 2]);
    });

    test('the split is unchanged: a quiz with a sheet is Marked, whatever the order', () {
      final all = [c(1, 'A', changed: t(1)), c(2, 'B', changed: t(9), scanned: true), c(3, 'C', changed: t(5), scanned: true)];
      for (final order in ListOrder.values) {
        final s = homeSections(all, order, true);
        expect(s.comingUp.map((x) => x.quiz.id), [1]);
        expect(s.done.map((x) => x.quiz.id).toSet(), {2, 3});
      }
      expect(ids(homeSections(all).done), [2, 3]); // the default is Changed, newest first
    });
  });

  test('day falls back to createdAt, date only', () {
    expect(q(1, created: DateTime(2026, 3, 2, 17)).day, DateTime(2026, 3, 2));
    expect(q(1).day, isNull);
  });

  test('todo covers each branch', () {
    expect(todo(q(1)), 'Not printed yet');
    expect(todo(q(1, printed: today)), 'Answer key not set');
    expect(todo(q(1, printed: today, key: '{}')), 'Printed, key set');
    // Sheets came from copies of it: it was printed somehow.
    expect(todo(q(1, sheets: [sheet(1)])), 'Answer key not set');
  });

  test('quizSummaries counts only matched sheets of the latest class', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, {
      'name': 'Quiz',
      'sections': [
        {'type': 'options', 'options': 4, 'count': 2},
      ],
    });
    await db.markPrinted(id);
    await db.setKey(id, '{"questions":{}}');
    final list = await db.addClassList('P');
    int? last;
    for (var i = 0; i < 40; i++) {
      last = await db.addStudent(classListId: list, studentId: '$i', name: 'S$i');
      if (i < 38) {
        await db.addSheet(quizId: id, classListId: list, studentRowId: last, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      }
    }
    await db.addSheet(quizId: id, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    await wereThere(db);
    final s = (await quizSummaries(db)).single;
    expect(s.latestClass, (name: 'P', scanned: 38, total: 40));
    expect(todo(s), '38 of 40 scanned');
  });

  test('a removed student leaves both numbers of the scanned count, and their sheet stays on the quiz', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, {'name': 'Quiz', 'sections': [{'type': 'options', 'options': 4, 'count': 2}]});
    await db.markPrinted(id);
    await db.setKey(id, '{"questions":{}}');
    final list = await db.addClassList('P');
    final other = await db.addClassList('Q');
    final ana = await db.addStudent(classListId: list, studentId: '1', name: 'Ana');
    final ben = await db.addStudent(classListId: list, studentId: '2', name: 'Ben');
    await db.addStudent(classListId: list, studentId: '3', name: 'Cy');
    await db.addStudent(classListId: other, studentId: '4', name: 'Di');
    for (final s in [ana, ben]) {
      await db.addSheet(quizId: id, classListId: list, studentRowId: s, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    }
    await db.setQuizClasses(id, [list, other]);
    await db.removeStudent(ben);
    final s = (await quizSummaries(db)).single;
    expect(s.latestClass, (name: 'P', scanned: 1, total: 2));
    expect(s.sheets, hasLength(2));
    final p = s.classes.firstWhere((c) => c.list.id == list);
    final q = s.classes.firstWhere((c) => c.list.id == other);
    expect((p.scanned, p.total), (1, 2));
    expect(q.total, 1); // sizes are per class
    expect(p.unfinished, isTrue); // Cy is still to scan
    expect(todo(s), '1 of 2 scanned');
  });

  group('inProgress', () {
    late AppDb db;
    setUp(() => db = AppDb.memory());
    tearDown(() => db.close());

    Future<int> quiz(String name) =>
        createQuiz(db, {'name': name, 'sections': [{'type': 'options', 'options': 4, 'count': 2}]});
    Future<int> klass(String name, int size) async {
      final list = await db.addClassList(name);
      for (var i = 0; i < size; i++) {
        await db.addStudent(classListId: list, studentId: '$name$i', name: '$name$i');
      }
      return list;
    }

    /// Scans the next [n] students of [list] who have no sheet on [quizId].
    Future<void> scan(int quizId, int list, int n, {String flags = '[]'}) async {
      final done = {for (final s in await db.sheetsFor(quizId)) s.studentRowId};
      final rows = [for (final s in await db.studentsIn(list)) if (!done.contains(s.id)) s.id];
      for (final r in rows.take(n)) {
        await db.addSheet(quizId: quizId, classListId: list, studentRowId: r, responsesJson: '{}', flagsJson: flags, resolvedJson: '{}');
      }
    }

    const flag = '[{"question":"q1","reason":"erased","cells":[[0,0]],"suggestion":"A"}]';

    test('nothing scanned: no quiz is in progress, even with classes assigned', () async {
      final id = await quiz('A');
      await db.setQuizClasses(id, [await klass('P', 3)]);
      expect(inProgress(await quizSummaries(db)), isNull);
    });

    test('a class with every sheet scanned and checked is finished', () async {
      final id = await quiz('A');
      final p = await klass('P', 2);
      await scan(id, p, 2);
      expect(inProgress(await quizSummaries(db)), isNull);
    });

    test('every sheet scanned but one still to check is in progress', () async {
      final id = await quiz('A');
      final p = await klass('P', 2);
      await scan(id, p, 1);
      await scan(id, p, 1, flags: flag);
      final card = inProgress(await quizSummaries(db))!;
      expect((card.cls.scanned, card.cls.total, card.cls.toCheck), (2, 2, 1));
    });

    test('an unmatched sheet counts as to check, not as scanned', () async {
      final id = await quiz('A');
      final p = await klass('P', 1);
      await db.addSheet(quizId: id, classListId: p, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      final card = inProgress(await quizSummaries(db))!;
      expect((card.cls.scanned, card.cls.toCheck), (0, 1));
    });

    test('the most recent scan among unfinished quizzes wins, a newer finished quiz does not', () async {
      final old = await quiz('Old'), mid = await quiz('Mid'), fin = await quiz('Finished');
      final p = await klass('P', 2), q = await klass('Q', 2), r = await klass('R', 1);
      await scan(old, p, 1);
      await scan(mid, q, 1);
      await scan(fin, r, 1);
      expect(inProgress(await quizSummaries(db))!.quiz.quiz.id, mid);
      await scan(old, p, 0);
      await scan(mid, q, 1);
      expect(inProgress(await quizSummaries(db))!.quiz.quiz.id, old);
    });

    test('the most recently scanned unfinished class is the one to continue', () async {
      final id = await quiz('A');
      final p = await klass('P', 2), q = await klass('Q', 2);
      await scan(id, p, 1);
      await scan(id, q, 1);
      final card = inProgress(await quizSummaries(db))!;
      expect(card.cls.id, q);
      await scan(id, q, 1); // Q finished: back to P
      expect(inProgress(await quizSummaries(db))!.cls.id, p);
    });

    test('a finished class passes on to an assigned class with no sheets yet', () async {
      final id = await quiz('A');
      final p = await klass('P', 1), q = await klass('Q', 2);
      await db.setQuizClasses(id, [p, q]);
      await scan(id, p, 1);
      final card = inProgress(await quizSummaries(db))!;
      expect((card.cls.id, card.cls.name, card.cls.scanned, card.cls.total), (q, 'Q', 0, 2));
    });
  });

  test('homeLine: questions and what is next, or class and sheets once marked', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, {'name': 'A', 'sections': [{'type': 'options', 'options': 4, 'count': 2}]});
    expect(homeLine((await quizSummaries(db)).single), '2 questions · not printed yet');
    final p = await db.addClassList('P'), r = await db.addClassList('R');
    Future<void> sheet(int list) =>
        db.addSheet(quizId: id, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
    await sheet(p);
    // an unmatched sheet is one to check
    expect(homeLine((await quizSummaries(db)).single), 'P · 1 sheet · 1 to check');
    await sheet(r);
    expect(homeLine((await quizSummaries(db)).single), '2 classes · 2 sheets · 2 to check');
  });
}
