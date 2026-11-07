import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/report.dart';
import 'package:flutter_test/flutter_test.dart';

Student _student(int id, String name) =>
    Student(id: id, classListId: 1, studentId: '$id', name: name);

ReportRow _row(ReportResult r) => ReportRow(
    const Quiz(id: 1, name: 'Q', templateJson: '{}', passPercent: 70),
    r);

StudentReport _report(String name, List<ReportResult> results, {int id = 1}) =>
    StudentReport(_student(id, name), 'Class', [for (final r in results) _row(r)], null);

ClassQuizSummary _sum({int total = 40, int scanned = 0, int toCheck = 0, int counted = 0, int passed = 0, int unscored = 0}) =>
    ClassQuizSummary(total: total, scanned: scanned, toCheck: toCheck, counted: counted, passed: passed, unscored: unscored);

void main() {
  group('byLastName', () {
    test('byLastName sorts by it, then by name, then id', () {
      final list = byLastName([
        _report('Ana Reyes', [], id: 1),
        _report('Ben Cruz', [], id: 2),
        _report('Zoe Cruz', [], id: 3),
        _report('Cruz, Ben', [], id: 4),
      ]);
      expect(list.map((r) => r.student.id), [2, 4, 3, 1]);
    });
  });

  group('cell states', () {
    test('hidden: check, tile, Missed, dash; no key is a check', () {
      CellView hidden(ReportResult r) => cellOf(r, scores: false);
      expect(hidden(ReportResult.passed), (cell: Cell.check, below: false));
      expect(hidden(ReportResult.below), (cell: Cell.check, below: false)); // hidden scores hide pass and fail too
      expect(hidden(ReportResult.toCheck).cell, Cell.tile);
      expect(hidden(ReportResult.notMatched).cell, Cell.tile);
      expect(hidden(ReportResult.missed).cell, Cell.missed);
      expect(hidden(ReportResult.noKey).cell, Cell.check);
      expect(hidden(ReportResult.notScanned).cell, Cell.dash);
    });

    test('shown: scores, red below pass, no key is a dash', () {
      CellView shown(ReportResult r) => cellOf(r, scores: true);
      expect(shown(ReportResult.passed), (cell: Cell.score, below: false));
      expect(shown(ReportResult.below), (cell: Cell.score, below: true));
      expect(shown(ReportResult.toCheck).cell, Cell.tile);
      expect(shown(ReportResult.notMatched).cell, Cell.tile);
      expect(shown(ReportResult.missed).cell, Cell.missed);
      expect(shown(ReportResult.noKey).cell, Cell.dash);
      expect(shown(ReportResult.notScanned).cell, Cell.dash);
    });
  });

  group('table columns', () {
    test('every quiz is a column, so a Missed on the first one counts', () {
      final r = _report('A', List.filled(5, ReportResult.passed)..[0] = ReportResult.missed);
      expect(isMissing(r), isTrue);
    });

    test('short names come from the quiz name', () {
      expect(shortQuizName('Math Quiz 3'), 'Quiz 3');
      expect(shortQuizName('Quiz 12'), 'Quiz 12');
      expect(shortQuizName('Intro Quiz'), 'Intro');
      expect(shortQuizName('Long Division'), 'Long Division');
      expect(shortQuizName('  Unit 2 Test  '), 'Unit 2');
    });
  });

  group('chips', () {
    test('Missing is a Missed result; To check is to check or not matched; not scanned is neither', () {
      final missed = _report('A', [ReportResult.passed, ReportResult.missed]);
      final check = _report('B', [ReportResult.toCheck, ReportResult.passed]);
      final lost = _report('C', [ReportResult.notMatched]);
      final none = _report('D', [ReportResult.notScanned]);
      expect([missed, check, lost, none].map(isMissing), [true, false, false, false]);
      expect([missed, check, lost, none].map(needsCheck), [false, true, true, false]);
    });
  });

  group('summary', () {
    test('below is scored minus passed; not scanned is the rest of the class', () {
      final s = _sum(scanned: 32, toCheck: 3, counted: 29, passed: 21);
      expect(s.below, 8);
      expect(s.notScanned, 8);
    });

    test('Done needs nothing to check and either everyone scanned or a newer quiz', () {
      expect(_sum(scanned: 40, counted: 40, passed: 30).done(newerQuizExists: false), isTrue);
      expect(_sum(scanned: 38, counted: 38, passed: 27).done(newerQuizExists: false), isFalse);
      expect(_sum(scanned: 38, counted: 38, passed: 27).done(newerQuizExists: true), isTrue);
      expect(_sum(scanned: 40, toCheck: 1, counted: 39).done(newerQuizExists: true), isFalse);
    });

    test('no false Done: no students, no sheets, or no key', () {
      expect(_sum(total: 0).done(newerQuizExists: true), isFalse);
      expect(_sum().done(newerQuizExists: true), isFalse);
      expect(_sum(scanned: 40, unscored: 40).done(newerQuizExists: true), isFalse);
    });

    test('a class whose only sheets were moved in is not Done', () {
      const s = ClassQuizSummary(total: 2, scanned: 2, toCheck: 0, counted: 2, passed: 2, unscored: 0, onlyMoved: true);
      expect(s.done(newerQuizExists: true), isFalse);
    });

    test('absent is said only of a Done quiz', () {
      final s = _sum(scanned: 38, counted: 38, passed: 27);
      expect(s.absent(newerQuizExists: false), 0);
      expect(s.scannedText(newerQuizExists: false), '38 of 40 scanned');
      expect(s.absent(newerQuizExists: true), 2);
      expect(s.scannedText(newerQuizExists: true), '38 scanned, 2 absent');
      expect(_sum(scanned: 40, counted: 40).scannedText(newerQuizExists: true), '40 of 40 scanned');
    });
  });
}
