import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/routing.dart';
import 'package:flutter_test/flutter_test.dart';

ClassList _c(int id) => ClassList(id: id, name: 'C$id');
Student _s(int row, int cls, String id, {String? name}) => Student(id: row, classListId: cls, studentId: id, name: name ?? 'S$row');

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
    // The ID is unreadable, but a student sits in S and in another class using the quiz: nothing may match or move.
    final r = _saved(_route(id: null, using: [10, 20], students: {..._in10, 20: [_s(2, 20, '111')]}));
    expect((r.classListId, r.student, r.moved), (10, null, null));
    // and from another quiz it is still not matched, only moved by quiz
    final o = _saved(_route(id: null, sheetQuiz: 2, using: [20], students: {20: [_s(2, 20, '111')]}));
    expect((o.classListId, o.student, o.moved), (20, null, MovedFrom.quiz));
  });
  test('rule2_save_in_selected', () {
    final r = _saved(_route(students: _in10));
    expect((r.classListId, r.student?.id, r.moved), (10, 1, null));
  });
  test('rule2_student_on_two_lists_stays_in_selected', () {
    // the same person on two lists: the names match, however they are cased, accented or ordered
    for (final other in ['s1', 'Ana Reyes', 'Reyes, Ana', 'ANA  REYES']) {
      final mine = {10: [_s(1, 10, '111', name: 'Reyes, Ana')]};
      final r = _saved(_route(using: [10, 20], students: {...mine, 20: [_s(2, 20, '111', name: other == 's1' ? 'Reyes, Ana' : other)]}));
      expect((r.classListId, r.moved), (10, null), reason: other);
    }
    final accents = _saved(_route(using: [10, 20], students: {10: [_s(1, 10, '111', name: 'Nuñez, Ángel')], 20: [_s(2, 20, '111', name: 'Nunez, Angel')]}));
    expect(accents.classListId, 10);
  });
  test('rule2_same_id_different_names_asks_which_class', () {
    // review finding 4: roll numbers repeat across classes, so two different children must not be merged
    final r = _route(using: [10, 20], students: {10: [_s(1, 10, '111', name: 'Ana')], 20: [_s(2, 20, '111', name: 'Ben')]});
    expect((r as AskWhichClass).options.map((c) => c.id), [10, 20]);
  });
  test('rule2_one_other_class_with_a_different_name_is_enough_to_ask', () {
    final r = _route(
        using: [10, 20, 30],
        all: [10, 20, 30],
        students: {10: [_s(1, 10, '111', name: 'Ana')], 20: [_s(2, 20, '111', name: 'Ana')], 30: [_s(3, 30, '111', name: 'Ben')]});
    expect(r, isA<AskWhichClass>());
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
  test('removed_student_id_is_unknown', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final cls = await db.addClassList('C');
    final id = await db.addStudent(classListId: cls, studentId: '111', name: 'Ana');
    Future<SaveSheet> route(String read) async => _saved(routeSheet(
          sheetQuizId: 1,
          selectedQuizId: 1,
          selectedClassId: cls,
          readId: read,
          quizClasses: [ClassList(id: cls, name: 'C')],
          allClasses: [ClassList(id: cls, name: 'C')],
          activeStudents: {cls: await db.studentsIn(cls)},
        ));
    expect((await route('111')).student?.id, id);
    await db.removeStudent(id);
    expect((await route('111')).student, isNull); // rule 6: unmatched in S
    expect(await db.addStudent(classListId: cls, studentId: '0111', name: 'Ana B'), id); // Add to class brings them back
    expect((await db.studentsIn(cls, includeRemoved: true)).length, 1);
    expect((await route('111')).student?.id, id);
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

  group('rules that need their own case', () {
    test('rule2_needs_selected_class_to_use_the_quiz', () {
      final r = _route(sheetQuiz: 2, using: [20], students: {..._in10, 20: <Student>[]});
      expect((r as AskAddClass).options.map((o) => o.$1.id), [10]);
    });
    test('rule4_asks_inside_a_quiz', () {
      final r = _route(using: [10, 20, 30], cls: 10, students: {20: [_s(2, 20, '111')], 30: [_s(3, 30, '111')]});
      expect((r as AskWhichClass).options.map((c) => c.id), [20, 30]);
    });
    test('rule3_beats_rule5', () {
      final r = _saved(_route(using: [10, 20], students: {20: [_s(2, 20, '111')], 30: [_s(3, 30, '111')]}));
      expect((r.classListId, r.student?.id), (20, 2));
    });
    test('rule5_single_class_still_asks', () {
      final r = _route(students: {20: [_s(2, 20, '111')]});
      expect(r, isA<AskAddClass>());
    });
    test('rule5_options_carry_their_own_student', () {
      final r = _route(students: {20: [_s(2, 20, '111')], 30: [_s(3, 30, '111')]}) as AskAddClass;
      expect([for (final o in r.options) (o.$1.id, o.$2.id)], [(20, 2), (30, 3)]);
    });
    test('rule5_applies_when_quiz_has_no_classes', () {
      final r = _route(using: const [], students: {20: [_s(2, 20, '111')]});
      expect((r as AskAddClass).options.single.$1.id, 20);
    });
    test('fallback_several_classes_asks_inside_a_quiz', () {
      expect(_route(sheetQuiz: 2, cls: 99, id: null, using: [10, 20]), isA<AskWhichClass>());
    });
  });

  group('ask routes carry moved', () {
    final other = {20: [_s(2, 20, '111')], 30: [_s(3, 30, '111')]};
    test('rule 4: quiz, class, none', () {
      expect((_route(sheetQuiz: 2, using: [20, 30], students: other) as AskWhichClass).moved, MovedFrom.quiz);
      expect((_route(using: [20, 30], students: other) as AskWhichClass).moved, MovedFrom.klass);
      expect((_route(quiz: null, cls: null, using: [20, 30], students: other) as AskWhichClass).moved, isNull);
    });
    test('fallback ask: quiz, none', () {
      expect((_route(sheetQuiz: 2, cls: 99, id: null, using: [10, 20]) as AskWhichClass).moved, MovedFrom.quiz);
      expect((_route(cls: 99, id: null, using: [10, 20]) as AskWhichClass).moved, isNull);
      expect((_route(quiz: null, cls: null, id: null, using: [10, 20]) as AskWhichClass).moved, isNull);
    });
    test('class to add: quiz, none', () {
      expect((_route(sheetQuiz: 2, using: const [], id: null) as AskClassToAdd).moved, MovedFrom.quiz);
      expect((_route(using: const [], id: null) as AskClassToAdd).moved, isNull);
    });
    test('rule 5: quiz, class, none', () {
      expect((_route(sheetQuiz: 2, students: other) as AskAddClass).moved, MovedFrom.quiz);
      expect((_route(students: other) as AskAddClass).moved, MovedFrom.klass);
      expect((_route(quiz: null, cls: null, students: other) as AskAddClass).moved, isNull);
    });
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
      expect(_saved(_route(cls: 99, using: [10])).moved, isNull); // fallback in D's only class, not S
    });
    test('other_quiz_unclear_id_is_moved', () {
      expect(_saved(_route(sheetQuiz: 2, id: null)).moved, MovedFrom.quiz);
    });
    test('from_home_never_moved', () {
      expect(_saved(_route(sheetQuiz: 2, quiz: null, cls: null, using: [20], students: {20: [_s(2, 20, '111')]})).moved, isNull);
      expect(_saved(_route(sheetQuiz: 2, quiz: null, cls: null, using: [20], id: null)).moved, isNull);
    });
  });

  group('review of fa7a0e1 and the owner\'s ID addition', () {
    final two = {10: [_s(1, 10, '111', name: 'Ana')], 20: [_s(2, 20, '111', name: 'Ben')]};

    test('rule 2 asks with the selected class offered as the whole stack', () {
      final r = _route(using: [10, 20], students: two) as AskWhichClass;
      expect((r.stackOf?.id, r.moved), (10, MovedFrom.klass));
      // rule 4 does not offer it: the selected class is not one of the options
      expect((_route(using: [10, 20, 30], cls: 10, students: {20: [_s(2, 20, '111')], 30: [_s(3, 30, '111')]}) as AskWhichClass).stackOf, isNull);
    });

    test('the selected class is never a class move, other classes are', () {
      expect(movedIn(10, 10, MovedFrom.klass), isNull);
      expect(movedIn(10, 10, MovedFrom.quiz), MovedFrom.quiz);
      expect(movedIn(20, 10, MovedFrom.klass), MovedFrom.klass);
    });

    test('stackIsSelected saves in S with no question, only for rule 2', () {
      final r = routeSheet(
          sheetQuizId: 1, selectedQuizId: 1, selectedClassId: 10, readId: '111', quizClasses: [_c(10), _c(20)], allClasses: [_c(10), _c(20)], activeStudents: two, stackIsSelected: true);
      expect(((r as SaveSheet).classListId, r.student?.id, r.moved), (10, 1, null));
      // an ID that is only in the other class still goes by rule 3
      final three = routeSheet(
          sheetQuizId: 1, selectedQuizId: 1, selectedClassId: 10, readId: '222', quizClasses: [_c(10), _c(20)], allClasses: [_c(10), _c(20)],
          activeStudents: {10: [_s(1, 10, '111')], 20: [_s(2, 20, '222')]}, stackIsSelected: true);
      expect(((three as SaveSheet).classListId, three.moved), (20, MovedFrom.klass));
    });

    test('names with no letters are never the same person', () {
      for (final n in ['-', '?', '']) {
        final r = _route(using: [10, 20], students: {10: [_s(1, 10, '111', name: n)], 20: [_s(2, 20, '111', name: n)]});
        expect(r, isA<AskWhichClass>(), reason: n);
      }
    });
  });
}
