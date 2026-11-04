import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show OpeningDetails, QueryExecutor, QueryExecutorUser;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _quiz(AppDb db, int id, {String name = 'Quiz'}) =>
    db.addQuiz(id: id, name: name, templateJson: jsonEncode({'id': id, 'name': name}));

const _spec = {
  'name': 'Quiz',
  'sections': [
    {'type': 'options', 'options': 4, 'count': 5}
  ]
};

class _V1User implements QueryExecutorUser {
  @override
  int get schemaVersion => 1;
  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) async {}
}

void main() {
  test('a quiz and 3 sheets survive closing and reopening the file', () async {
    final dir = Directory.systemTemp.createTempSync('bl_db');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/app.sqlite');

    var db = AppDb.open(file);
    await _quiz(db, 7);
    final list = await db.addClassList('Period 3');
    for (var i = 0; i < 3; i++) {
      await db.addSheet(
        quizId: 7,
        classListId: list,
        responsesJson: jsonEncode({'q1': 'A', 'student_id': '00421$i'}),
        flagsJson: '[]',
        resolvedJson: '{}',
        nameCrop: Uint8List.fromList([i, 1, 2]),
      );
    }
    await db.close(); // as if the app was killed: nothing but the file is kept

    db = AppDb.open(file);
    addTearDown(db.close);
    final sheets = await db.sheetsFor(7);
    expect(sheets, hasLength(3));
    expect(jsonDecode(sheets[2].responsesJson)['student_id'], '004212'); // text, zeros kept
    expect(sheets[1].nameCrop, [1, 1, 2]);
    expect((await db.getQuiz(7))!.name, 'Quiz');
  });

  test('nextTemplateId is max(existing)+1 and skips used ids', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    expect(await db.nextTemplateId(), 1);
    await _quiz(db, 1002);
    await _quiz(db, 5);
    expect(await db.nextTemplateId(), 1003);
  });

  test('a printed quiz cannot be edited', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    await _quiz(db, 10, name: 'Unit 4');
    await db.updateQuiz(10, name: 'Unit 4b', templateJson: jsonEncode({'id': 10}));
    expect((await db.getQuiz(10))!.name, 'Unit 4b');

    await db.markPrinted(10);
    expect(() => db.updateQuiz(10, name: 'x', templateJson: '{}'), throwsStateError);
  });

  test('student ids are unique within a class list', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final a = await db.addClassList('A'), b = await db.addClassList('B');
    await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
    await db.addStudent(classListId: b, studentId: '004217', name: 'Ada');
    expect(() => db.addStudent(classListId: a, studentId: '004217', name: 'Dup'), throwsA(anything));
    expect((await db.studentsIn(a)).single.studentId, '004217');
  });

  test('a v1 database upgrades and keeps its data', () async {
    final dir = Directory.systemTemp.createTempSync('bl_v1');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/app.sqlite');
    final raw = NativeDatabase(file);
    await raw.ensureOpen(_V1User());
    for (final stmt in '''
      CREATE TABLE quizzes (id INTEGER NOT NULL, name TEXT NOT NULL, template_json TEXT NOT NULL,
        key_json TEXT NULL, printed_at INTEGER NULL, PRIMARY KEY (id));
      CREATE TABLE class_lists (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, name TEXT NOT NULL);
      CREATE TABLE students (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        class_list_id INTEGER NOT NULL REFERENCES class_lists (id), student_id TEXT NOT NULL,
        name TEXT NOT NULL, UNIQUE (class_list_id, student_id));
      CREATE TABLE sheets (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        quiz_id INTEGER NOT NULL REFERENCES quizzes (id),
        class_list_id INTEGER NOT NULL REFERENCES class_lists (id),
        student_row_id INTEGER NULL REFERENCES students (id), responses_json TEXT NOT NULL,
        flags_json TEXT NOT NULL, resolved_json TEXT NOT NULL, name_crop BLOB NULL,
        created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)));
      INSERT INTO quizzes (id, name, template_json) VALUES (3, 'Old quiz', '{}');
      INSERT INTO quizzes (id, name, template_json, printed_at) VALUES (4, 'Printed quiz', '{}', 1700000000);
      INSERT INTO class_lists (name) VALUES ('Period 1');
      INSERT INTO students (class_list_id, student_id, name) VALUES (1, '004217', 'Ada');
      INSERT INTO sheets (quiz_id, class_list_id, student_row_id, responses_json, flags_json, resolved_json)
        VALUES (3, 1, 1, '{}', '[]', '{}');
      UPDATE sheets SET created_at = 1750000000;
      PRAGMA user_version = 1;
    '''.split(';')) {
      if (stmt.trim().isNotEmpty) await raw.runCustom(stmt);
    }
    await raw.close();

    final db = AppDb.open(file);
    addTearDown(db.close);
    final q = (await db.getQuiz(3))!;
    expect(q.name, 'Old quiz');
    expect(q.quizDate, isNull);
    // old quizzes are dated by their first scan, or when they were printed, so Home can sort them
    expect(q.createdAt, DateTime.fromMillisecondsSinceEpoch(1750000000 * 1000));
    expect((await db.getQuiz(4))!.createdAt, DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000));
    expect(await db.sheetsFor(3), hasLength(1));
    expect(await db.allClassLists(), hasLength(1));
    expect(await db.studentsIn(1), hasLength(1));
    await db.setPref('a', 'b'); // prefs table exists after upgrade
  });

  test('new quizzes record when they were made and their date', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, _spec, quizDate: DateTime(2026, 11, 10));
    final q = (await db.getQuiz(id))!;
    expect(q.quizDate, DateTime(2026, 11, 10));
    expect(q.createdAt!.difference(DateTime.now()).abs(), lessThan(const Duration(seconds: 5)));
    expect((await db.getQuiz(await createQuiz(db, _spec)))!.quizDate, isNull);
  });

  test('a printed quiz can still change its date', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final id = await createQuiz(db, _spec, quizDate: DateTime(2026, 11, 10));
    await db.markPrinted(id);
    await db.setQuizDate(id, DateTime(2026, 12, 1));
    expect((await db.getQuiz(id))!.quizDate, DateTime(2026, 12, 1));
  });

  test('prefs round-trip', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    await db.setPref('feedback', 'sound');
    expect(await db.getPref('feedback'), 'sound');
    await db.setPref('feedback', 'both');
    expect(await db.getPref('feedback'), 'both');
    expect(await db.getPref('x'), isNull);
  });
}
