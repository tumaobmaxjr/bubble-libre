import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/data/stats.dart';
import 'package:bubblelibre/data/tries.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/seed_sample.dart';

void main() {
  late Directory tmp;
  late ProviderContainer phone;
  late AppDb db;
  late List<QuizSummary> all;
  final today = DateTime(2026, 11, 5);

  QuizSummary quiz(String name) => all.firstWhere((q) => q.quiz.name == name);
  Future<Map<int, Student>> students() async => {for (final s in await db.allStudents()) s.id: s};

  /// The sample, restored the way Settings restores a backup file: unpack the workbook, check it, swap it in.
  Future<void> restore(DateTime day) async {
    final xlsx = '${tmp.path}/sample-${day.toIso8601String().substring(0, 10)}.xlsx';
    await writeSample(xlsx, today: day);
    final inner = '${tmp.path}/inner.sqlite';
    expect(await extractBackupDb(xlsx, inner), isTrue);
    expect(await AppDb.memory().backupContents(inner), isNotNull);
    final live = File('${tmp.path}/live.sqlite');
    AppDb.open(live).close();
    phone = ProviderContainer(overrides: [
      dbFileProvider.overrideWithValue(() async => live),
      dbProvider.overrideWith((ref) {
        final d = AppDb.open(live);
        ref.onDispose(() => d.close().catchError((Object _) {}));
        return d;
      }),
    ]);
    addTearDown(phone.dispose);
    await phone.read(restoreDbProvider)(inner);
    db = phone.read(dbProvider);
    all = await quizSummaries(db);
  }

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('seed_sample');
    await restore(today);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('restoring the sample reaches Home with the in-progress card: 32 of 40 scanned, 3 to check', () {
    final card = inProgress(all)!;
    expect(card.quiz.quiz.name, 'Math Quiz 3');
    expect(card.cls.name, 'Grade 8 Malunggay');
    expect((card.cls.scanned, card.cls.total, card.cls.toCheck), (32, 40, 3));
    expect(card.quiz.toCheck, 3);
    final kamagong = card.quiz.classes.firstWhere((c) => c.name == 'Grade 8 Kamagong');
    expect((kamagong.scanned, kamagong.total), (0, 38));
  });

  test('11 classes: some custom colours, some none, one with ñ, one with very long names', () async {
    final lists = await db.allClassLists();
    expect(lists, hasLength(11));
    expect(lists.where((c) => c.color != null), hasLength(greaterThan(5)));
    expect(lists.where((c) => c.color == null), isNotEmpty);
    expect(lists.every((c) => c.color == null || isClassColor(c.color!)), isTrue);
    expect(lists.any((c) => c.name.contains('ñ')), isTrue);
    expect((await db.allStudents()).any((s) => s.name.length >= 45), isTrue);
  });

  test('coming up with no key, and a draft', () {
    final soon = quiz('Science Quiz 2');
    expect(soon.sheets, isEmpty);
    expect(soon.quiz.keyJson, isNull);
    expect(soon.day!.isAfter(today), isTrue);
    expect(todo(soon), 'Answer key not set');
    expect(homeSections(all).comingUp, contains(soon));
    final draft = quiz('Filipino Quiz 4');
    expect(draft.sheets, isEmpty);
    expect([draft.quiz.printedAt, draft.quiz.keyJson, draft.quiz.quizDate], everyElement(isNull));
    expect(todo(draft), 'Not printed yet');
  });

  test('marked quizzes: one class average above its pass mark, one below', () {
    final good = quiz('English Quiz 1'), bad = quiz('Araling Panlipunan Quiz 2');
    double mean(QuizSummary q) => classStats(countedSheets(q.sheets, q.quiz.retakeRule), q.quiz.passPercent).mps!;
    expect(mean(good), greaterThanOrEqualTo(good.quiz.passPercent));
    expect(mean(bad), lessThan(bad.quiz.passPercent));
    expect(homeSections(all).done, containsAll([good, bad]));
  });

  test('mixed True/False and A to D', () {
    final blocks = (jsonDecode(quiz('Science Quiz 1').quiz.templateJson)['blocks'] as List).map((b) => b['type']);
    expect(blocks, containsAll(['true_false', 'options']));
    expect(quiz('Science Quiz 1').sheets.expand((s) => s.responses.values), containsAll(['T', 'F', 'A']));
  });

  test('one quiz across three classes, each with sheets', () {
    final q = quiz('Periodic Test 1');
    expect(q.classes, hasLength(3));
    expect(q.classes.every((c) => q.hasSheets(c)), isTrue);
  });

  test('one student has pass marks 60, 70 and 75 on three quizzes, and 70% on each', () async {
    final ana = (await db.allStudents()).firstWhere((s) => s.name == 'Reyes, Ana');
    final marks = <int, double>{};
    for (final n in ['Reading Quiz 1', 'Reading Quiz 2', 'Reading Quiz 3']) {
      final q = quiz(n);
      marks[q.quiz.passPercent] = q.sheets.firstWhere((s) => s.student?.id == ana.id).percent!;
    }
    expect(marks, {60: 70.0, 70: 70.0, 75: 70.0});
  });

  test('erased and double marks each have a crop that is a PNG', () {
    final sheets = quiz('Math Quiz 3').sheets;
    for (final reason in ['erased', 'multiple']) {
      final s = sheets.firstWhere((s) => s.openFlags.any((f) => f.reason == reason));
      final f = s.openFlags.firstWhere((f) => f.reason == reason);
      expect(s.crops[f.questionId]!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: reason);
      expect(s.score, isNull); // not graded until checked
    }
  });

  test('an unknown student: a sheet whose ID is not on the class list', () async {
    final s = quiz('Math Quiz 3').sheets.firstWhere((s) => s.student == null && s.responses['student_id'] == '004291');
    expect(s.toCheck, 1);
    expect((await db.studentsIn(s.row.classListId)).any((x) => x.studentId == '004291'), isFalse);
  });

  test('a removed student keeps their sheet and score; they are off the class list', () async {
    final q = quiz('Reading Survey 66');
    final gone = (await db.allStudents(includeRemoved: true)).where((s) => s.removedAt != null).single;
    expect((await db.allStudents()).any((s) => s.id == gone.id), isFalse);
    expect(q.sheets.where((s) => s.student?.id == gone.id).single.score, isNotNull);
  });

  test('moved sheets: one from another quiz, one from another class', () {
    expect(quiz('Science Quiz 1').sheets.where((s) => s.row.movedFrom == 'quiz'), hasLength(1));
    expect(quiz('Araling Panlipunan Quiz 2').sheets.where((s) => s.row.movedFrom == 'class'), hasLength(1));
  });

  test('an unmatched sheet on a graded quiz, and a scanned quiz with no answer key', () {
    expect(quiz('Reading Survey 66').sheets.where((s) => s.student == null && s.responses['student_id'] == '007777'), hasLength(1));
    final nokey = quiz('Filipino Quiz 3');
    expect(nokey.quiz.keyJson, isNull);
    expect(nokey.sheets, isNotEmpty);
  });

  test('a late enrollee, with a sheet whose ID could not be read', () async {
    final s = quiz('Periodic Test 1').sheets.firstWhere((s) => s.student == null && s.row.flagsJson.contains('student_id'));
    expect(clearlyReadId(s.row), isNull);
    final late = (await db.studentsIn(s.row.classListId)).firstWhere((x) => x.name == 'Bautista, Jonah');
    expect((await students()).values.where((x) => x.classListId == late.classListId).map((x) => x.id).reduce((a, b) => a > b ? a : b), late.id);
    expect(jsonDecode(s.row.flagsJson).single['suggestion'], late.studentId);
  });

  test('an absent student: on the list, no sheet, nothing to check', () {
    final c = quiz('English Quiz 1').classes.firstWhere((c) => c.left == 1);
    expect(c.toCheck, 0);
  });

  test('a 66-question A to E quiz and a 12-digit ID quiz', () async {
    final big = quiz('Reading Survey 66');
    expect(questionCount(templateOf(big.quiz)), 66);
    expect(specOf(big.quiz)!['sections'], [
      {'type': 'options', 'options': 5, 'count': 66}
    ]);
    expect(big.sheets, isNotEmpty);
    final lrn = quiz('LRN Quiz');
    expect(studentIdDigits(lrn.quiz), 12);
    expect(lrn.sheets.every((s) => s.student != null && s.student!.studentId.length == 12), isTrue);
  });

  test('evidence photos are real WebP and only on the three sheets they show; the file is under 30 MB', () async {
    final photoed = <String>[];
    for (final q in all) {
      for (final s in q.sheets) {
        final p = await db.sheetPhoto(s.row.id);
        if (p == null) continue;
        expect(String.fromCharCodes(p.sublist(0, 4)) + String.fromCharCodes(p.sublist(8, 12)), 'RIFFWEBP');
        photoed.add('${q.quiz.name}:${s.responses['student_id']}');
      }
    }
    expect(photoed..sort(), ['Math Quiz 3:004217', 'Math Quiz 3:004218', 'Math Quiz 3:004291']);
    expect(File('${tmp.path}/sample-2026-11-05.xlsx').lengthSync(), lessThan(30 * 1024 * 1024));
  });

  test('deterministic, and dates follow the run date so the cards stay current', () async {
    final first = [for (final q in all) for (final s in q.sheets) '${q.quiz.name}${s.row.responsesJson}${s.row.flagsJson}'];
    await restore(DateTime(2027, 3, 1));
    final later = quiz('Science Quiz 2');
    expect(later.day, DateTime(2027, 3, 4));
    expect(inProgress(all)!.quiz.quiz.name, 'Math Quiz 3');
    expect([for (final q in all) for (final s in q.sheets) '${q.quiz.name}${s.row.responsesJson}${s.row.flagsJson}'], first);
  });
}
