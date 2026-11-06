import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/routing.dart';
import 'package:flutter_test/flutter_test.dart';

ClassList _c(int id) => ClassList(id: id, name: 'C$id');
Student _s(int row, int cls, String id) => Student(id: row, classListId: cls, studentId: id, name: 'S$row');

SheetRoute _route({
  int sheetQuiz = 1,
  int? quiz = 1,
  int? cls = 10,
  String? id = '111',
  List<int> using = const [10],
  List<int> all = const [10, 20, 30],
  Map<int, List<Student>> students = const {},
}) =>
    routeSheet(
      sheetQuizId: sheetQuiz,
      selectedQuizId: quiz,
      selectedClassId: cls,
      readId: id,
      quizClasses: [for (final i in using) _c(i)],
      allClasses: [for (final i in all) _c(i)],
      activeStudents: students,
    );

final _in10 = {10: [_s(1, 10, '111')]};
SaveSheet _saved(SheetRoute r) => r as SaveSheet;

void main() {
  test('rule1_unclear_id_never_moves', () {
    final r = _saved(_route(id: null, students: {20: [_s(2, 20, '111')]}, using: [10, 20]));
    expect(r.classListId, 10);
    expect(r.student, isNull);
    expect(r.moved, isNull);
  });
  test('rule2_save_in_selected', () {
    final r = _saved(_route(students: _in10));
    expect((r.classListId, r.student?.id, r.moved), (10, 1, null));
  });
  test('rule2_student_on_two_lists_stays_in_selected', () {
    final r = _saved(_route(using: [10, 20], students: {..._in10, 20: [_s(2, 20, '111')]}));
    expect((r.classListId, r.moved), (10, null));
  });
  test('rule3_only_class_with_id', () {
    final r = _saved(_route(cls: 10, using: [10, 20], students: {20: [_s(2, 20, '111')]}));
    expect((r.classListId, r.student?.id, r.moved), (20, 2, MovedFrom.klass));
  });
  test('rule4_two_classes_ask', () {
    final r = _route(cls: null, quiz: null, using: [10, 20], students: {..._in10, 20: [_s(2, 20, '111')]});
    expect((r as AskWhichClass).options.map((c) => c.id), [10, 20]);
  });
  test('rule5_id_only_in_other_classes_asks_add', () {
    final r = _route(students: {20: [_s(2, 20, '111')], 30: [_s(3, 30, '111')]});
    expect((r as AskAddClass).options.map((o) => o.$1.id), [20, 30]);
  });
  test('rule6_id_nowhere_unmatched_in_fallback', () {
    final r = _saved(_route());
    expect((r.classListId, r.student, r.moved), (10, null, null));
  });
  test('removed_student_id_is_unknown', () {
    // A removed student isn't in activeStudents, so the ID is nowhere.
    final r = _saved(_route(students: {10: <Student>[]}));
    expect(r.student, isNull);
  });
  test('leading_zeros_match', () {
    expect(_saved(_route(id: '0111', students: _in10)).student?.id, 1);
  });

  test('fallback_selected_class_when_it_uses_quiz', () {
    expect(fallbackClass(sheetQuizId: 1, selectedClassId: 20, quizClasses: [_c(10), _c(20)], allClasses: [], activeStudents: {})?.classListId, 20);
  });
  test('fallback_only_class', () {
    expect(fallbackClass(sheetQuizId: 1, selectedClassId: 99, quizClasses: [_c(10)], allClasses: [], activeStudents: {})?.classListId, 10);
  });
  test('fallback_several_classes_asks', () {
    expect(fallbackClass(sheetQuizId: 1, quizClasses: [_c(10), _c(20)], allClasses: [], activeStudents: {}), isNull);
    expect(_route(cls: null, quiz: null, id: null, using: [10, 20]), isA<AskWhichClass>());
  });
  test('no_classes_asks_class_to_add', () {
    final r = _route(using: const [], id: null);
    expect((r as AskClassToAdd).options.length, 3);
  });

  group('moved table', () {
    test('other_quiz_matched_is_moved', () {
      final r = _saved(_route(sheetQuiz: 2, students: _in10));
      expect(r.moved, MovedFrom.quiz);
    });
    test('other_quiz_unmatched_is_moved', () {
      final r = _saved(_route(sheetQuiz: 2));
      expect((r.student, r.moved), (null, MovedFrom.quiz));
    });
    test('other_quiz_matched_in_other_class_is_quiz_move', () {
      final r = _saved(_route(sheetQuiz: 2, using: [20], students: {20: [_s(2, 20, '111')]}));
      expect(r.moved, MovedFrom.quiz);
    });
    test('same_quiz_other_class_is_class_move', () {
      final r = _saved(_route(using: [10, 20], cls: 10, students: {20: [_s(2, 20, '111')]}));
      expect(r.moved, MovedFrom.klass);
    });
    test('same_quiz_fallback_is_not_moved', () {
      expect(_saved(_route()).moved, isNull);
    });
    test('from_home_never_moved', () {
      expect(_saved(_route(sheetQuiz: 2, quiz: null, cls: null, using: [20], students: {20: [_s(2, 20, '111')]})).moved, isNull);
      expect(_saved(_route(sheetQuiz: 2, quiz: null, cls: null, using: [20], id: null)).moved, isNull);
    });
  });
}
