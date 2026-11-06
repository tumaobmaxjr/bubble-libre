import 'dart:convert';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/screens/scan_flow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDb db;
  late int mathQuiz, scienceQuiz; // A and B
  late int malunggay, kamagong, narra; // classes m, k, n
  late Student ana, ben, cara;

  Future<int> quiz(String name, {bool key = true}) async {
    final id = await createQuiz(db, {
      'name': name,
      'paper': 'a4',
      'student_id_digits': 6,
      'sections': [{'type': 'options', 'options': 4, 'count': 3}],
    });
    if (key) await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (var i = 1; i <= 3; i++) 'q$i': {'answer': 'A'}}}));
    return id;
  }

  Future<Student> student(int list, String id, String name) async {
    await db.addStudent(classListId: list, studentId: id, name: name);
    return (await db.studentsIn(list)).firstWhere((s) => s.studentId == id);
  }

  ScanOutcome sheet(int quizId, String? studentId, {bool idFlag = false, List<Flag> flags = const []}) => ScanOutcome(
        templateId: quizId,
        responses: {'student_id': studentId, 'q1': 'A', 'q2': 'A', 'q3': 'A'},
        flags: [if (idFlag) Flag(questionId: 'student_id', reason: 'ambiguous', cells: const []), ...flags],
      );

  Future<List<SheetRow>> sheetsOf(int quizId) => db.sheetsFor(quizId);

  setUp(() async {
    db = AppDb.memory();
    mathQuiz = await quiz('Math Quiz 3');
    scienceQuiz = await quiz('Science long test');
    malunggay = await db.addClassList('Grade 8 Malunggay');
    kamagong = await db.addClassList('Grade 8 Kamagong');
    narra = await db.addClassList('Grade 8 Narra');
    ana = await student(malunggay, '111111', 'Reyes, Ana');
    ben = await student(malunggay, '222222', 'Cruz, Ben');
    cara = await student(kamagong, '333333', 'Santos, Carla');
    await student(kamagong, '444444', 'Lim, Dan');
    await student(narra, '555555', 'Tan, Eli');
    await db.setQuizClasses(mathQuiz, [malunggay]);
    await db.setQuizClasses(scienceQuiz, [kamagong]);
  });
  tearDown(() => db.close());

  ScanFlow inMath() => ScanFlow(db, quizId: mathQuiz, classId: malunggay);

  test('moved_quiz_saved_and_listed', () async {
    final flow = inMath();
    await flow.handle(sheet(scienceQuiz, '333333'));
    final saved = await sheetsOf(scienceQuiz);
    expect(saved, hasLength(1));
    expect((saved.single.classListId, saved.single.studentRowId, saved.single.movedFrom), (kamagong, cara.id, 'quiz'));
    expect(flow.card, isA<MovedQuiz>());
    expect(flow.waiting, isFalse);
    expect(flow.movedThisVisit, [saved.single.id]);
    expect(await sheetsOf(mathQuiz), isEmpty);
  });

  test('moved_class_saved', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '333333'));
    final saved = (await sheetsOf(mathQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (kamagong, cara.id, 'class'));
    expect(flow.card, isA<MovedClass>());
    expect(flow.movedThisVisit, [saved.id]);
  });

  test('ask_card_saves_nothing_until_answered', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '333333')); // Carla is in a class that doesn't use the quiz
    expect(flow.card, isA<AddClass>());
    expect(flow.waiting, isTrue);
    expect(await sheetsOf(mathQuiz), isEmpty);
  });

  test('setAside_saves_nothing', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '333333'));
    flow.setAside();
    expect(flow.card, isNull);
    expect(flow.waiting, isFalse);
    expect(await sheetsOf(mathQuiz), isEmpty);
    expect(await db.classesOf(mathQuiz), [malunggay]);
  });

  test('add_class_links_it_and_next_sheet_does_not_ask', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '333333'));
    await flow.answer(await db.getClassList(kamagong));
    expect(await db.classesOf(mathQuiz), [malunggay, kamagong]);
    final first = (await sheetsOf(mathQuiz)).single;
    expect((first.classListId, first.studentRowId, first.movedFrom), (kamagong, cara.id, 'class')); // marker kept after the answer
    expect(flow.card, isA<MovedClass>());
    await flow.handle(sheet(mathQuiz, '444444'));
    expect(flow.card, isA<MovedClass>());
    expect(await sheetsOf(mathQuiz), hasLength(2));
  });

  test('leave_unmatched_chains_to_which_class', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final flow = ScanFlow(db); // from Home: no quiz or class selected
    await flow.handle(sheet(mathQuiz, '555555')); // Eli's class doesn't use the quiz
    expect(flow.card, isA<AddClass>());
    await flow.answer(ScanAnswer.leaveUnmatched);
    final which = flow.card as WhichClass;
    expect(which.options.map((c) => c.id), unorderedEquals([malunggay, kamagong]));
    expect(flow.waiting, isTrue);
    expect(await sheetsOf(mathQuiz), isEmpty);
    await flow.answer(which.options.firstWhere((c) => c.id == malunggay));
    final saved = (await sheetsOf(mathQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (malunggay, null, null));
    expect(flow.card, isA<UnknownId>());
  });

  test('which_class_answer_keeps_the_moved_marker', () async {
    final twin = await student(narra, '333333', 'Santos, Carla (Narra)'); // Carla's ID is on two lists
    await db.setQuizClasses(mathQuiz, [kamagong, narra]);
    final flow = inMath(); // class m doesn't use the quiz
    await flow.handle(sheet(mathQuiz, '333333'));
    final which = flow.card as WhichClass;
    expect(which.options.map((c) => c.id), unorderedEquals([kamagong, narra]));
    await flow.answer(which.options.firstWhere((c) => c.id == narra));
    final saved = (await sheetsOf(mathQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (narra, twin.id, 'class'));
  });

  test('leave_unmatched_keeps_the_moved_marker_of_another_quiz', () async {
    final flow = inMath();
    await flow.handle(sheet(scienceQuiz, '555555')); // Eli's class doesn't use Science
    expect(flow.card, isA<AddClass>());
    await flow.answer(ScanAnswer.leaveUnmatched);
    final saved = (await sheetsOf(scienceQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (kamagong, null, 'quiz'));
    expect(flow.card, isA<MovedQuiz>());
    expect((flow.card as MovedQuiz).unmatched, isTrue);
  });

  test('class_to_add_answer_links_the_class_and_keeps_the_moved_marker', () async {
    await db.setQuizClasses(scienceQuiz, []);
    final flow = inMath();
    await flow.handle(sheet(scienceQuiz, '999999')); // nobody has this ID
    expect(flow.card, isA<ClassToAdd>());
    expect((flow.card as ClassToAdd).options, hasLength(3));
    expect(await sheetsOf(scienceQuiz), isEmpty);
    await flow.answer(await db.getClassList(narra));
    expect(await db.classesOf(scienceQuiz), [narra]);
    final saved = (await sheetsOf(scienceQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (narra, null, 'quiz'));
  });

  test('no_classes_at_all_saves_nothing', () async {
    for (final c in await db.allClassLists()) {
      await db.deleteClassList(c.id);
    }
    final flow = ScanFlow(db);
    await flow.handle(sheet(mathQuiz, '111111'));
    expect(flow.card, isA<ClassToAdd>());
    expect((flow.card as ClassToAdd).options, isEmpty);
    expect(await sheetsOf(mathQuiz), isEmpty);
  });

  test('flagged_id_is_never_moved', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '333333', idFlag: true)); // Carla's ID, but the reading was unclear
    final saved = (await sheetsOf(mathQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (malunggay, null, null));
    expect(flow.card, isA<NoStudentId>());
    expect(flow.movedThisVisit, isEmpty);
  });

  test('missing_id_is_never_moved', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, null));
    final saved = (await sheetsOf(mathQuiz)).single;
    expect((saved.classListId, saved.studentRowId, saved.movedFrom), (malunggay, null, null));
    expect(flow.card, isA<NoStudentId>());
  });

  test('no_id_saved_before_card', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, null));
    expect(await sheetsOf(mathQuiz), hasLength(1));
    expect(flow.card, isA<NoStudentId>());
    expect(flow.waiting, isTrue);
  });

  test('already_scanned_holds_new_sheet', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '111111'));
    await flow.handle(sheet(mathQuiz, '111111'));
    expect(flow.card, isA<AlreadyScanned>());
    expect(flow.waiting, isTrue);
    expect(await sheetsOf(mathQuiz), hasLength(1));
  });

  test('keep_first_discards_new', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '111111'));
    final first = (await sheetsOf(mathQuiz)).single.id;
    await flow.handle(sheet(mathQuiz, '111111'));
    await flow.answer(ScanAnswer.keepFirst);
    expect((await sheetsOf(mathQuiz)).map((s) => s.id), [first]);
    expect(flow.card, isNull);
    expect(flow.waiting, isFalse);
  });

  test('replace_runs_on_destination', () async {
    final flow = inMath();
    await flow.handle(sheet(scienceQuiz, '333333')); // moved to Science / Kamagong
    final first = (await sheetsOf(scienceQuiz)).single.id;
    await flow.handle(sheet(scienceQuiz, '333333'));
    expect(flow.card, isA<AlreadyScanned>());
    await flow.answer(ScanAnswer.replace);
    final now = (await sheetsOf(scienceQuiz)).single;
    expect(now.id, isNot(first));
    expect((now.classListId, now.studentRowId, now.movedFrom), (kamagong, cara.id, 'quiz'));
    expect(flow.movedThisVisit, [now.id]); // the replaced sheet drops out
  });

  test('unknown_id_add_to_class_restores_removed_student', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '111111'));
    final oldSheet = (await sheetsOf(mathQuiz)).single;
    await db.removeStudent(ana.id);
    await flow.handle(sheet(mathQuiz, '111111')); // a removed student's ID is unknown
    expect(flow.card, isA<UnknownId>());
    expect(await sheetsOf(mathQuiz), hasLength(2));
    await flow.answer(NewStudent('Reyes, Ana M.'));
    final all = await db.studentsIn(malunggay, includeRemoved: true);
    expect(all.map((s) => s.id), unorderedEquals([ana.id, ben.id])); // no duplicate row
    expect(all.firstWhere((s) => s.id == ana.id).removedAt, isNull);
    expect(all.firstWhere((s) => s.id == ana.id).name, 'Reyes, Ana M.');
    expect(flow.card, isA<AlreadyScanned>()); // they already have a sheet on this quiz: their old score is kept
    await flow.answer(ScanAnswer.keepFirst);
    final left = await sheetsOf(mathQuiz);
    expect((left.single.id, left.single.studentRowId), (oldSheet.id, ana.id));
  });

  test('unknown_id_add_to_class_links_the_sheet', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '888888'));
    expect(flow.card, isA<UnknownId>());
    await flow.answer(NewStudent('Go, Fay'));
    final fay = (await db.studentsIn(malunggay)).firstWhere((s) => s.studentId == '888888');
    expect((await sheetsOf(mathQuiz)).single.studentRowId, fay.id);
    expect(flow.card, isA<Saved>());
  });

  test('pick_student_other_class_moves_without_marker', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, null));
    expect(flow.card, isA<NoStudentId>());
    await flow.answer(cara);
    final moved = (await sheetsOf(mathQuiz)).single;
    expect((moved.classListId, moved.studentRowId, moved.movedFrom), (kamagong, cara.id, null));
    expect(flow.movedThisVisit, isEmpty);
    expect(await db.classesOf(mathQuiz), [malunggay, kamagong]);
  });

  test('pick_student_runs_duplicate_check', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final first = await db.addSheet(
        quizId: mathQuiz, classListId: kamagong, studentRowId: cara.id, responsesJson: '{"student_id":"333333"}', flagsJson: '[]', resolvedJson: '{}');
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, null));
    final fresh = (await sheetsOf(mathQuiz)).firstWhere((s) => s.id != first);
    await flow.answer(cara);
    expect(flow.card, isA<AlreadyScanned>());
    expect((await sheetsOf(mathQuiz)).firstWhere((s) => s.id == fresh.id).studentRowId, isNull); // nothing moved yet
    await flow.answer(ScanAnswer.replace);
    final left = await sheetsOf(mathQuiz);
    expect((left.single.id, left.single.classListId, left.single.studentRowId), (fresh.id, kamagong, cara.id));
  });

  test('pick_student_keep_first_removes_the_new_sheet', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final first = await db.addSheet(
        quizId: mathQuiz, classListId: kamagong, studentRowId: cara.id, responsesJson: '{"student_id":"333333"}', flagsJson: '[]', resolvedJson: '{}');
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, null));
    await flow.answer(cara);
    await flow.answer(ScanAnswer.keepFirst);
    expect((await sheetsOf(mathQuiz)).map((s) => s.id), [first]);
  });

  test('same_sheet_in_view_after_answer_no_double_save', () async {
    final flow = inMath();
    final same = sheet(mathQuiz, '111111');
    await Future.wait([flow.handle(same), flow.handle(same)]); // read twice at once
    expect(await sheetsOf(mathQuiz), hasLength(1));
    expect(flow.card, isA<Saved>());

    await flow.handle(sheet(mathQuiz, '333333')); // an ask card
    expect(flow.card, isA<AddClass>());
    await flow.handle(sheet(mathQuiz, '333333')); // the same sheet read again while the card is open
    expect(flow.card, isA<AddClass>());
    final carla = await db.getClassList(kamagong);
    await Future.wait([flow.answer(carla), flow.answer(carla)]); // a double tap
    expect(await sheetsOf(mathQuiz), hasLength(2));
    expect(flow.card, isA<MovedClass>());

    await flow.handle(sheet(mathQuiz, '333333')); // still in view after the answer: asks, never saves twice
    expect(flow.card, isA<AlreadyScanned>());
    expect(await sheetsOf(mathQuiz), hasLength(2));
  });

  test('dispose_with_card_open_saves_nothing', () async {
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '333333'));
    expect(flow.waiting, isTrue);
    flow.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(await sheetsOf(mathQuiz), isEmpty);
    expect(await db.classesOf(mathQuiz), [malunggay]);
  });

  test('removed_moved_sheet_drops_from_list', () async {
    final flow = inMath();
    await flow.handle(sheet(scienceQuiz, '333333'));
    final id = flow.movedThisVisit.single;
    await flow.removeMoved(id);
    expect(flow.movedThisVisit, isEmpty);
    expect(await sheetsOf(scienceQuiz), isEmpty);
  });

  test('not_on_phone_and_cant_read_cards', () {
    final flow = inMath();
    flow.failed(QuizNotOnPhone('no template'));
    expect(flow.card, isA<NotOnPhone>());
    expect(flow.waiting, isFalse);
    flow.failed(ScanFailure('Only 3 markers found'));
    expect(flow.card, isA<CantRead>());
    expect(flow.waiting, isFalse);
  });

  test('cards_for_clean_flagged_and_no_key_sheets', () async {
    final noKey = await quiz('No key yet', key: false);
    await db.setQuizClasses(noKey, [malunggay]);
    final flow = inMath();
    await flow.handle(sheet(mathQuiz, '111111'));
    expect(flow.card, isA<Saved>());
    await flow.handle(sheet(mathQuiz, '222222', flags: [Flag(questionId: 'q2', reason: 'erased', cells: const [(0, 0)])]));
    expect((flow.card as CheckQuestion).sheet.openFlags.single.questionId, 'q2');
    final home = ScanFlow(db); // from Home: the sheet's own quiz, nothing moved
    await home.handle(sheet(noKey, '111111'));
    expect(home.card, isA<SavedNoKey>());
    expect(flow.savedThisVisit, 2);
  });
}
