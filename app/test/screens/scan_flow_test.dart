import 'dart:convert';
import 'dart:typed_data';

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

  test('a clean scan\'s Saved card carries the straightened photo, as it was read', () async {
    final photo = Uint8List.fromList([9, 8, 7]);
    final flow = inMath();
    await flow.handle(ScanOutcome(
        templateId: mathQuiz, responses: {'student_id': '111111', 'q1': 'A', 'q2': 'A', 'q3': 'A'}, flags: const [], photoWebp: photo));
    expect((flow.card as Saved).photo, photo);
    final noPhoto = inMath();
    await noPhoto.handle(sheet(mathQuiz, '222222'));
    expect((noPhoto.card as Saved).photo, isNull);
  });

  test('forget drops a removed sheet from the visit: the saved count and the moved list', () async {
    final flow = inMath();
    await flow.handle(sheet(scienceQuiz, '333333')); // moved to another quiz
    final id = (await sheetsOf(scienceQuiz)).single.id;
    expect(flow.savedThisVisit, 1);
    expect(flow.movedThisVisit, [id]);
    var told = 0;
    flow.addListener(() => told++);
    flow.forget(id);
    expect(flow.savedThisVisit, 0);
    expect(flow.movedThisVisit, isEmpty);
    expect(flow.savedIds, isEmpty);
    expect(told, 1);
  });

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
    expect(flow.card, isA<LeftUnmatched>()); // the teacher chose this: no further question
    expect(flow.waiting, isFalse);
  });

  test('which_class_answer_keeps_the_moved_marker', () async {
    final twin = await student(narra, '333333', 'Santos, Carla (Narra)'); // Carla's ID is on two lists
    await db.setQuizClasses(mathQuiz, [kamagong, narra]);
    final flow = inMath(); // class m doesn't use the quiz
    await flow.handle(sheet(mathQuiz, '333333'));
    final which = flow.card as WhichClass;
    expect(which.options.map((c) => c.id), unorderedEquals([kamagong, narra]));
    expect(which.readId, '333333'); // the ID really is on these lists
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

  group('a class picked in the scanner that is not on the quiz yet', () {
    setUp(() => db.setQuizClasses(mathQuiz, []));

    test('its own sheets are saved there, not marked as moved, and link it', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      final saved = (await sheetsOf(mathQuiz)).single;
      expect((saved.classListId, saved.studentRowId, saved.movedFrom), (malunggay, ana.id, null));
      expect(flow.card, isA<Saved>());
      expect(flow.movedThisVisit, isEmpty);
      expect(await db.classesOf(mathQuiz), [malunggay]);
    });

    test('a no-ID or unknown-ID sheet is saved in the picked class, with no question about classes', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, null));
      expect(flow.card, isA<NoStudentId>());
      flow.setAside();
      await flow.handle(sheet(mathQuiz, '999999'));
      expect(flow.card, isA<UnknownId>());
      expect((await sheetsOf(mathQuiz)).map((s) => s.classListId), [malunggay, malunggay]);
    });

    test('a sheet of another quiz whose class is the picked one still asks to add it', () async {
      final flow = inMath();
      await flow.handle(sheet(scienceQuiz, '111111')); // Ana is in the picked class, which Science does not use
      expect(flow.card, isA<AddClass>());
    });
  });

  test('which_class_for_an_unmatched_sheet_does_not_say_the_id_is_on_lists', () async {
    await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
    final flow = ScanFlow(db);
    await flow.handle(sheet(mathQuiz, '999999')); // on no list
    expect((flow.card as WhichClass).readId, isNull);
  });

  group('the same sheet with no clear ID read twice', () {
    test('no ID: the second read asks and saves nothing', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, null));
      flow.setAside();
      await flow.handle(sheet(mathQuiz, null));
      expect(flow.card, isA<AlreadyScanned>());
      expect(await sheetsOf(mathQuiz), hasLength(1));
    });

    test('flagged ID from another quiz: one row, one moved sheet, and a question', () async {
      final flow = inMath();
      await flow.handle(sheet(scienceQuiz, '333333', idFlag: true));
      await flow.handle(sheet(scienceQuiz, '333333', idFlag: true));
      expect(flow.card, isA<AlreadyScanned>());
      expect(await sheetsOf(scienceQuiz), hasLength(1));
      expect(flow.movedThisVisit, hasLength(1));
    });

    test('a different sheet with no ID is not held back', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, null));
      flow.setAside();
      await flow.handle(ScanOutcome(
          templateId: mathQuiz, responses: {'student_id': null, 'q1': 'B', 'q2': 'A', 'q3': 'A'}, flags: const []));
      expect(await sheetsOf(mathQuiz), hasLength(2));
    });
  });

  group('failures', () {
    Future<void> failInserts() => db.customStatement(
        "CREATE TRIGGER no_sheets BEFORE INSERT ON sheets BEGIN SELECT RAISE(ABORT, 'disk full'); END");
    Future<void> allowInserts() => db.customStatement('DROP TRIGGER no_sheets');

    test('a card that fails after the save still says the sheet was saved, and keeps it listed', () async {
      await db.setKey(scienceQuiz, 'not json');
      final flow = inMath();
      await flow.handle(sheet(scienceQuiz, '333333'));
      final saved = (await sheetsOf(scienceQuiz)).single;
      expect(flow.card, isA<Trouble>());
      expect((flow.card as Trouble).saved, isTrue);
      expect(flow.movedThisVisit, [saved.id]);
      expect(flow.waiting, isFalse);
    });

    test('a sheet that cannot be saved says so, nothing is saved, and the next read works', () async {
      final flow = inMath();
      await failInserts();
      await flow.handle(sheet(mathQuiz, '111111'));
      expect(flow.card, isA<Trouble>());
      expect((flow.card as Trouble).saved, isFalse);
      await allowInserts();
      expect(await sheetsOf(mathQuiz), isEmpty);
      await flow.handle(sheet(mathQuiz, '111111'));
      expect(flow.card, isA<Saved>());
    });

    test('a Replace that fails keeps the card and the held sheet, and works when tried again', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      final first = (await sheetsOf(mathQuiz)).single.id;
      await flow.handle(sheet(mathQuiz, '111111'));
      expect(flow.card, isA<AlreadyScanned>());
      await failInserts();
      await expectLater(flow.answer(ScanAnswer.replace), throwsA(anything));
      expect(flow.card, isA<AlreadyScanned>());
      expect((await sheetsOf(mathQuiz)).map((s) => s.id), [first]);
      await allowInserts();
      await flow.answer(ScanAnswer.replace);
      final now = (await sheetsOf(mathQuiz)).single;
      expect(now.id, isNot(first));
    });
  });

  test('sheets_saved_so_far_counts_sheets_kept', () async {
    final flow = ScanFlow(db);
    await flow.handle(sheet(mathQuiz, '111111'));
    await flow.handle(sheet(mathQuiz, '111111'));
    await flow.answer(ScanAnswer.replace);
    expect(flow.savedThisVisit, 1);
    await flow.handle(sheet(mathQuiz, null));
    flow.setAside();
    expect(flow.savedThisVisit, 2);
  });

  test('after_leave_unmatched_the_class_is_named_and_add_to_class_is_not_offered', () async {
    await db.setQuizClasses(mathQuiz, []);
    final flow = ScanFlow(db);
    await flow.handle(sheet(mathQuiz, '111111')); // Ana's class does not use the quiz
    await flow.answer(ScanAnswer.leaveUnmatched);
    expect(flow.card, isA<ClassToAdd>());
    await flow.answer(await db.getClassList(malunggay)); // her own class: the sheet still stays unmatched
    expect(flow.card, isA<LeftUnmatched>());
    expect((flow.card as LeftUnmatched).list.id, malunggay);
    expect((await sheetsOf(mathQuiz)).single.studentRowId, isNull);
  });

  group('a waiting card whose sheet changed meanwhile (review finding 2)', () {
    test('matched on the check screen: Add to class leaves the sheet with its student and drops the card', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '999999'));
      expect(flow.card, isA<UnknownId>());
      final saved = (await sheetsOf(mathQuiz)).single;
      await db.setSheetStudent(saved.id, ben.id); // the teacher matched it on the check screen
      await flow.answer(const NewStudent('Typed Name'));
      expect((await sheetsOf(mathQuiz)).single.studentRowId, ben.id);
      expect((await db.studentsIn(malunggay)).map((s) => s.name), isNot(contains('Typed Name')));
      expect(flow.card, isNull);
    });

    test('removed on the check screen: Pick student saves nothing and says nothing was saved', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '999999'));
      await db.deleteSheet((await sheetsOf(mathQuiz)).single.id);
      await flow.answer(ben);
      expect(await sheetsOf(mathQuiz), isEmpty);
      expect(flow.card, isNull);
    });

    test('the same for No student ID', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '', idFlag: true));
      expect(flow.card, isA<NoStudentId>());
      await db.deleteSheet((await sheetsOf(mathQuiz)).single.id);
      await flow.answer(ben);
      expect(await sheetsOf(mathQuiz), isEmpty);
      expect(flow.card, isNull);
    });
  });

  test('cant_read_once_per_sheet: the same sheet refused again keeps its card; a new sheet or Retake gives a new one', () {
    final flow = inMath();
    flow.failed(ScanFailure('x'));
    final first = flow.card;
    flow.failed(ScanFailure('x'), sameSheet: true);
    expect(flow.card, same(first));
    flow.failed(ScanFailure('x')); // the gate saw a different sheet
    expect(flow.card, isNot(same(first)));
    final second = flow.card;
    flow.setAside(); // Retake
    flow.failed(ScanFailure('x'), sameSheet: true);
    expect(flow.card, isA<CantRead>());
    expect(flow.card, isNot(same(second)));
  });

  test('the same sheet refused for another reason gets that reason\'s card', () {
    final flow = inMath();
    flow.failed(ScanFailure('x', ScanReason.bent));
    flow.failed(ScanFailure('x', ScanReason.unclear), sameSheet: true);
    expect((flow.card as CantRead).reason, ScanReason.unclear);
  });

  test('UncutSheet shows the Cut card, saves nothing, does not pause, signals once per sheet', () async {
    final flow = inMath();
    flow.failed(UncutSheet('Cut the sheet in half first'));
    expect((flow.card as CutFirst).title, 'Cut the sheet in half first');
    expect(flow.waiting, isFalse);
    expect(await sheetsOf(mathQuiz), isEmpty);
    final first = flow.card;
    flow.failed(UncutSheet('Cut the sheet in half first'), sameSheet: true);
    expect(flow.card, same(first));
    flow.failed(UncutSheet('Cut the page into 4 first'));
    expect((flow.card as CutFirst).title, 'Cut the page into 4 first');
    flow.failed(ScanFailure('x'), sameSheet: true); // another reason is a new card
    expect(flow.card, isA<CantRead>());
  });

  group('rule 2 asks when two classes share an ID with different names (review of fa7a0e1, owner\'s ID addition)', () {
    late Student zed;
    late ClassList mal;
    setUp(() async {
      zed = await student(kamagong, '111111', 'Diaz, Zed'); // Ana Reyes\'s number in another class
      await db.setQuizClasses(mathQuiz, [malunggay, kamagong]);
      mal = await db.getClassList(malunggay);
    });

    test('picking the class being scanned is not a move, and picking the other one is', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      expect((flow.card as WhichClass).stackOf?.id, malunggay);
      await flow.answer(mal);
      expect(flow.card, isA<Saved>());
      expect(flow.movedThisVisit, isEmpty);
      expect((await sheetsOf(mathQuiz)).single.movedFrom, isNull);
      flow.setAside();
      await flow.handle(sheet(mathQuiz, '111111', ));
      await flow.answer(await db.getClassList(kamagong)); // Zed\'s paper: this one did move
      expect(flow.card, isA<MovedClass>());
      expect(flow.movedThisVisit, hasLength(1));
    });

    test('stack_choice_skips_question', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      await flow.answer(AllOfStack(mal));
      expect(flow.card, isA<Saved>());
      flow.setAside();
      await flow.handle(sheet(mathQuiz, '111111'));
      expect(flow.card, isA<AlreadyScanned>()); // saved in S with no question: Ana already has her sheet
      flow.setAside();
      await flow.handle(sheet(mathQuiz, '222222'));
      expect(flow.card, isA<Saved>()); // other rules did not change
      expect(await sheetsOf(mathQuiz), hasLength(2));
    });

    test('stack_choice_resets_on_leaving', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      await flow.answer(AllOfStack(mal));
      flow.dispose();
      final next = inMath(); // a new visit to the scanner
      await next.handle(sheet(mathQuiz, '111111'));
      expect(next.card, isA<WhichClass>());
    });

    test('stack_choice_resets_on_class_change', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      await flow.answer(AllOfStack(mal));
      flow.setAside();
      flow.classId = kamagong;
      flow.classId = malunggay; // changed away and back: the choice was about the class before
      await flow.handle(sheet(mathQuiz, '111111'));
      expect(flow.card, isA<WhichClass>());
    });

    test('stack_choice_never_marks_moved', () async {
      final flow = inMath();
      await flow.handle(sheet(mathQuiz, '111111'));
      await flow.answer(AllOfStack(mal));
      flow.setAside();
      await flow.handle(sheet(mathQuiz, '222222'));
      expect(flow.movedThisVisit, isEmpty);
      for (final s in await sheetsOf(mathQuiz)) {
        expect(s.movedFrom, isNull);
      }
      expect(zed.studentId, '111111');
    });
  });
}
