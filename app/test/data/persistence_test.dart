import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show MigrationStrategy, OpeningDetails, QueryExecutor, QueryExecutorUser, Variable;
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

class _OldUser implements QueryExecutorUser {
  _OldUser(this.schemaVersion);
  @override
  final int schemaVersion;
  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) async {}
}

const _v1 = '''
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
''';

const _v2 = '''
  CREATE TABLE quizzes (id INTEGER NOT NULL, name TEXT NOT NULL, template_json TEXT NOT NULL,
    key_json TEXT NULL, printed_at INTEGER NULL, quiz_date INTEGER NULL, created_at INTEGER NULL,
    PRIMARY KEY (id));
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
  CREATE TABLE prefs (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key));
  INSERT INTO quizzes (id, name, template_json, quiz_date) VALUES (3, 'Old quiz', '{}', 1000);
  INSERT INTO class_lists (name) VALUES ('Period 1');
  INSERT INTO students (class_list_id, student_id, name) VALUES (1, '004217', 'Ada');
  INSERT INTO sheets (quiz_id, class_list_id, student_row_id, responses_json, flags_json, resolved_json, name_crop)
    VALUES (3, 1, 1, '{"q1":"A"}', '[]', '{}', x'010203');
  INSERT INTO prefs (key, value) VALUES ('feedback', 'sound');
  PRAGMA user_version = 2;
''';

const _v3 = '''
  CREATE TABLE quizzes (id INTEGER NOT NULL, name TEXT NOT NULL, template_json TEXT NOT NULL,
    key_json TEXT NULL, printed_at INTEGER NULL, quiz_date INTEGER NULL, created_at INTEGER NULL,
    PRIMARY KEY (id));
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
  CREATE TABLE sheet_photos (sheet_id INTEGER NOT NULL REFERENCES sheets (id) ON DELETE CASCADE,
    webp BLOB NOT NULL, PRIMARY KEY (sheet_id));
  CREATE TABLE prefs (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key));
  INSERT INTO quizzes (id, name, template_json, key_json, printed_at) VALUES (3, 'Scanned', '{}', '{"questions":{}}', 1700000000);
  INSERT INTO quizzes (id, name, template_json) VALUES (4, 'Never scanned', '{}');
  INSERT INTO class_lists (name) VALUES ('Period 1');
  INSERT INTO class_lists (name) VALUES ('Period 2');
  INSERT INTO class_lists (name) VALUES ('Period 3');
  INSERT INTO students (class_list_id, student_id, name) VALUES (1, '004217', 'Ada');
  INSERT INTO sheets (quiz_id, class_list_id, student_row_id, responses_json, flags_json, resolved_json, name_crop)
    VALUES (3, 1, 1, '{"q1":"A"}', '[]', '{}', x'010203');
  INSERT INTO sheets (quiz_id, class_list_id, responses_json, flags_json, resolved_json) VALUES (3, 1, '{}', '[]', '{}');
  INSERT INTO sheets (quiz_id, class_list_id, responses_json, flags_json, resolved_json) VALUES (3, 2, '{}', '[]', '{}');
  INSERT INTO sheet_photos (sheet_id, webp) VALUES (1, x'09');
  INSERT INTO sheet_photos (sheet_id, webp) VALUES (3, x'0A');
  INSERT INTO prefs (key, value) VALUES ('theme', 'dark');
  PRAGMA user_version = 3;
''';

const _v4 = '''
  CREATE TABLE quizzes (id INTEGER NOT NULL, name TEXT NOT NULL, template_json TEXT NOT NULL,
    key_json TEXT NULL, printed_at INTEGER NULL, quiz_date INTEGER NULL, created_at INTEGER NULL,
    pass_percent INTEGER NOT NULL DEFAULT 70, PRIMARY KEY (id));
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
  CREATE TABLE sheet_photos (sheet_id INTEGER NOT NULL REFERENCES sheets (id) ON DELETE CASCADE,
    webp BLOB NOT NULL, PRIMARY KEY (sheet_id));
  CREATE TABLE quiz_classes (quiz_id INTEGER NOT NULL REFERENCES quizzes (id) ON DELETE CASCADE,
    class_list_id INTEGER NOT NULL REFERENCES class_lists (id) ON DELETE CASCADE,
    PRIMARY KEY (quiz_id, class_list_id));
  CREATE TABLE prefs (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key));
  INSERT INTO quizzes (id, name, template_json, key_json, printed_at, pass_percent) VALUES (3, 'Scanned', '{}', '{"questions":{}}', 1700000000, 60);
  INSERT INTO quizzes (id, name, template_json) VALUES (4, 'Never scanned', '{}');
  INSERT INTO class_lists (name) VALUES ('Period 1');
  INSERT INTO class_lists (name) VALUES ('Period 2');
  INSERT INTO students (class_list_id, student_id, name) VALUES (1, '004217', 'Ada');
  INSERT INTO sheets (quiz_id, class_list_id, student_row_id, responses_json, flags_json, resolved_json, name_crop)
    VALUES (3, 1, 1, '{"q1":"A"}', '[]', '{}', x'010203');
  INSERT INTO sheets (quiz_id, class_list_id, responses_json, flags_json, resolved_json) VALUES (3, 2, '{}', '[]', '{}');
  INSERT INTO sheet_photos (sheet_id, webp) VALUES (1, x'09');
  INSERT INTO quiz_classes (quiz_id, class_list_id) VALUES (3, 1);
  INSERT INTO quiz_classes (quiz_id, class_list_id) VALUES (3, 2);
  INSERT INTO quiz_classes (quiz_id, class_list_id) VALUES (4, 2);
  INSERT INTO prefs (key, value) VALUES ('theme', 'dark');
  PRAGMA user_version = 4;
''';

/// What version 5 left: the v4 file plus the class colour.
final _v5 = _v4.replaceFirst('PRAGMA user_version = 4;', '''
  ALTER TABLE class_lists ADD COLUMN color TEXT NULL;
  INSERT INTO students (class_list_id, student_id, name) VALUES (2, '000018', 'Ben');
  PRAGMA user_version = 5;
''');

/// What version 6 left: the v5 file plus a student's removal date and where a sheet was moved from.
final _v6 = _v5.replaceFirst('PRAGMA user_version = 5;', '''
  ALTER TABLE students ADD COLUMN removed_at INTEGER NULL;
  ALTER TABLE sheets ADD COLUMN moved_from TEXT NULL;
  PRAGMA user_version = 6;
''');

/// What version 7 left: the v6 file plus retakes and marks.
final _v7 = _v6.replaceFirst('PRAGMA user_version = 6;', '''
  ALTER TABLE quizzes ADD COLUMN retake_of INTEGER NULL;
  ALTER TABLE quizzes ADD COLUMN retake_rule TEXT NULL;
  CREATE TABLE student_marks (quiz_id INTEGER NOT NULL REFERENCES quizzes (id) ON DELETE CASCADE, student_row_id INTEGER NOT NULL REFERENCES students (id) ON DELETE CASCADE, mark TEXT NOT NULL, PRIMARY KEY (quiz_id, student_row_id));
  INSERT INTO student_marks (quiz_id, student_row_id, mark) VALUES (3, 1, 'excused');
  PRAGMA user_version = 7;
''');

/// What version 8 left: the v7 file plus when students came and went. Three classes: Period 1's Ada has all three dates
/// (the latest, back_at, is newer than the sheet), Period 2 has Ben with no dates but a sheet, Period 3 has nothing at all.
final _v8 = _v7.replaceFirst('PRAGMA user_version = 7;', '''
  ALTER TABLE students ADD COLUMN added_at INTEGER NULL;
  ALTER TABLE students ADD COLUMN left_at INTEGER NULL;
  ALTER TABLE students ADD COLUMN back_at INTEGER NULL;
  INSERT INTO class_lists (name) VALUES ('Period 3');
  UPDATE students SET added_at = 1700000500, left_at = 1700000900, back_at = 1700001500 WHERE id = 1;
  UPDATE quizzes SET created_at = 1700000100 WHERE id = 3;
  UPDATE quizzes SET created_at = 1700003000 WHERE id = 4;
  UPDATE sheets SET created_at = 1700001000 WHERE id = 1;
  UPDATE sheets SET created_at = 1700002000 WHERE id = 2;
  PRAGMA user_version = 8;
''');

/// What version 9 left: the v8 file plus changed_at (triggers left out: the upgrade does not need them).
final _v9 = _v8.replaceFirst('PRAGMA user_version = 8;', '''
  ALTER TABLE quizzes ADD COLUMN changed_at INTEGER NULL;
  ALTER TABLE class_lists ADD COLUMN changed_at INTEGER NULL;
  PRAGMA user_version = 9;
''');

/// What version 10 left: the v9 file plus typed results.
final _v10 = _v9.replaceFirst('PRAGMA user_version = 9;', '''
  ALTER TABLE sheets ADD COLUMN typed INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE sheets ADD COLUMN typed_score REAL NULL;
  ALTER TABLE sheets ADD COLUMN typed_reason TEXT NULL;
  PRAGMA user_version = 10;
''');

/// A database file as version [version] of the app left it, from [sql].
Future<File> _oldFile(int version, String sql) async {
  final dir = Directory.systemTemp.createTempSync('bl_v$version');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/app.sqlite');
  await _onOldFile(file, version, sql);
  return file;
}

Future<void> _onOldFile(File file, int version, String sql) async {
  final raw = NativeDatabase(file);
  await raw.ensureOpen(_OldUser(version));
  for (final stmt in sql.split(';')) {
    if (stmt.trim().isNotEmpty) await raw.runCustom(stmt);
  }
  await raw.close();
}

/// The phone dies after the upgrade committed, before drift stamps the version itself.
class _KilledAfterUpgrade extends AppDb {
  _KilledAfterUpgrade(super.file) : super.open();

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: super.migration.onUpgrade,
        beforeOpen: (_) => throw StateError('killed'),
      );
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
    final sheets = await db.sheetsFor(7, withCrop: true);
    expect(sheets, hasLength(3));
    expect(jsonDecode(sheets[2].responsesJson)['student_id'], '004212'); // text, zeros kept
    expect(sheets[1].nameCrop, [1, 1, 2]);
    expect((await db.getQuiz(7))!.name, 'Quiz');
  });

  group('nextTemplateId', () {
    late AppDb db;
    setUp(() => db = AppDb.memory());
    tearDown(() => db.close());

    test('is random, within range, and shares no high or low value with a live quiz', () async {
      await _quiz(db, 1002);
      await _quiz(db, 5);
      for (var seed = 0; seed < 200; seed++) {
        db.random = Random(seed);
        final id = await db.nextTemplateId();
        expect(id, inInclusiveRange(1, 62499));
        expect(id ~/ 250, isNot(anyOf(1002 ~/ 250, 5 ~/ 250)));
        expect(id % 250, isNot(anyOf(1002 % 250, 5 % 250)));
      }
    });

    test('an id picked earlier is used only while nextTemplateId could still hand it out', () async {
      db.random = Random(4);
      final picked = await db.nextTemplateId();
      expect(await createQuiz(db, {'name': 'Kept'}, id: picked), picked);
      // another quiz made meanwhile shares the picked id's marker block: the earlier pick is no longer safe
      final next = await db.nextTemplateId();
      await _quiz(db, (next ~/ 250) * 250 + (next % 250 == 0 ? 1 : 0));
      expect(await db.templateIdFree(next), isFalse);
      final made = await createQuiz(db, {'name': 'Late'}, id: next);
      expect(made, isNot(next));
    });

    test('two phones (seeds) get different first ids', () async {
      db.random = Random(1);
      final one = await db.nextTemplateId();
      db.random = Random(2);
      expect(await db.nextTemplateId(), isNot(one));
    });

    test('no two live quizzes share a high or a low value across 249 creations', () async {
      db.random = Random(3);
      for (var i = 0; i < 249; i++) {
        await _quiz(db, await db.nextTemplateId());
      }
      final ids = [for (final q in await db.allQuizzes()) q.id];
      expect(ids.toSet(), hasLength(249));
      expect(ids.map((id) => id ~/ 250).toSet(), hasLength(249));
      expect(ids.map((id) => id % 250).toSet(), hasLength(249));
    });

    test('about 250 live: any unused id is handed out, never a live or a deleted one', () async {
      // Shrink the space to ids 62491..62499 with the floor, so a wrong pick shows at once. They all have
      // high 249, which a live quiz holds, so the fitting rules find nothing and the last fallback runs.
      await db.setPref('highest_deleted_template_id', '62490');
      await _quiz(db, 62495);
      await db.keepTemplateIds(0, {62498}); // deleted
      final handedOut = <int>{};
      for (var seed = 0; seed < 300; seed++) {
        db.random = Random(seed);
        handedOut.add(await db.nextTemplateId());
      }
      expect(handedOut, {62491, 62492, 62493, 62494, 62496, 62497, 62499});
    });

    test('id 0 is never handed out, even when it is the only id that fits the high and low rule', () async {
      // 249 live quizzes hold highs 1..249 and lows 1..249, so only high 0 with low 0 is left: id 0
      for (var h = 1; h < 250; h++) {
        await _quiz(db, h * 250 + h % 249 + 1);
      }
      for (var seed = 0; seed < 20; seed++) {
        db.random = Random(seed);
        expect(await db.nextTemplateId(), isNot(0));
      }
    });

    test('a deleted quiz\'s high and low values are avoided too, while others remain', () async {
      // its printed sheets are still out there: the top of one over the bottom of a new sheet would decode to a quiz
      await _quiz(db, 30100);
      await db.deleteQuiz(30100);
      await _quiz(db, 5); // a live one
      for (var seed = 0; seed < 300; seed++) {
        db.random = Random(seed);
        final id = await db.nextTemplateId();
        expect(id ~/ 250, isNot(anyOf(30100 ~/ 250, 5 ~/ 250)));
        expect(id % 250, isNot(anyOf(30100 % 250, 5 % 250)));
      }
    });

    test('when deleted quizzes have used up the values, it falls back to avoiding only live quizzes\' values', () async {
      // 250 deleted quizzes took every high and every low value; one quiz is live
      await db.keepTemplateIds(0, {for (var h = 0; h < 250; h++) h * 250 + (h + 1) % 250});
      await _quiz(db, 7 * 250 + 9);
      final (_, used) = await db.usedTemplateIds();
      for (var seed = 0; seed < 100; seed++) {
        db.random = Random(seed);
        final id = await db.nextTemplateId();
        expect(used.contains(id) || id == 7 * 250 + 9, isFalse);
        expect(id ~/ 250, isNot(7));
        expect(id % 250, isNot(9));
      }
    });

    test('keeps the error when no unused id exists', () async {
      await db.keepTemplateIds(62499, {});
      await expectLater(db.nextTemplateId(), throwsStateError);
    });

    test('ids at or below the frozen floor, and deleted ones, are never handed out', () async {
      await db.setPref('highest_deleted_template_id', '62000');
      await db.keepTemplateIds(0, {62001, 62002});
      for (var seed = 0; seed < 200; seed++) {
        db.random = Random(seed);
        expect(await db.nextTemplateId(), isNot(anyOf(lessThanOrEqualTo(62000), 62001, 62002)));
      }
    });

    test('deleting a quiz retires its id without raising the floor, so a random high id does not use up the space', () async {
      await _quiz(db, 40000);
      await db.deleteQuiz(40000);
      expect(await db.getPref('highest_deleted_template_id'), isNull);
      expect((await db.usedTemplateIds()).$2, {40000});
      db.random = Random(5);
      final seen = <int>{for (var i = 0; i < 100; i++) await db.nextTemplateId()};
      expect(seen.any((id) => id < 40000), isTrue);
      expect(seen, isNot(contains(40000)));
    });
  });

  test('a printed quiz cannot be edited', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    await _quiz(db, 10, name: 'Unit 4');
    await db.updateQuiz(10, name: 'Unit 4b', templateJson: jsonEncode({'id': 10}));
    expect((await db.getQuiz(10))!.name, 'Unit 4b');

    await db.markPrinted(10);
    await expectLater(db.updateQuiz(10, name: 'x', templateJson: '{}'), throwsStateError);
  });

  test('a printed quiz can be renamed: the name changes, nothing else', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    await db.addQuiz(
        id: 10,
        name: 'Unit 4',
        templateJson: jsonEncode({'id': 10, 'name': 'Unit 4', 'layout': 1, 'spec': {'name': 'Unit 4', 'sections': []}}));
    await db.setKey(10, '{"questions":{}}');
    await db.markPrinted(10);
    final before = (await db.getQuiz(10))!;

    await db.renameQuiz(10, 'Unit 4b');

    final q = (await db.getQuiz(10))!;
    expect(q.name, 'Unit 4b');
    expect(jsonDecode(q.templateJson), {'id': 10, 'name': 'Unit 4b', 'layout': 1, 'spec': {'name': 'Unit 4b', 'sections': []}});
    expect(q.keyJson, before.keyJson);
    expect(q.printedAt, before.printedAt);
  });

  test('student ids are unique within a class list', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final a = await db.addClassList('A'), b = await db.addClassList('B');
    await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
    await db.addStudent(classListId: b, studentId: '004217', name: 'Ada');
    await expectLater(db.addStudent(classListId: a, studentId: '004217', name: 'Dup'), throwsA(anything));
    expect((await db.studentsIn(a)).single.studentId, '004217');
  });

  test('a v1 database upgrades and keeps its data', () async {
    final file = await _oldFile(1, _v1);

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
    expect(await db.sheetPhoto(1), isNull); // and so does the photo table
    expect((await db.getQuiz(3))!.passPercent, 75); // through every migration to the latest
    expect(await db.classesOf(3), [1]);
    expect(await db.classesOf(4), isEmpty);
  });

  test('a v2 database upgrades, keeps its data, and old sheets have no photo', () async {
    final file = await _oldFile(2, _v2);

    final db = AppDb.open(file);
    addTearDown(db.close);
    expect(db.schemaVersion, 11);
    expect((await db.getQuiz(3))!.quizDate, isNotNull);
    expect(await db.getPref('feedback'), 'sound');
    expect((await db.studentsIn(1)).single.name, 'Ada');
    final sheet = (await db.sheetsFor(3, withCrop: true)).single;
    expect(sheet.responsesJson, '{"q1":"A"}');
    expect(sheet.nameCrop, [1, 2, 3]);
    expect(await db.sheetPhoto(sheet.id), isNull);
    expect((await db.getQuiz(3))!.passPercent, 75);
    expect(await db.classesOf(3), [1]);

    // the upgraded file behaves like a new one: a new sheet's photo goes with its row
    final added = await db.addSheet(
        quizId: 3, classListId: 1, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}', photo: Uint8List.fromList([9]));
    expect(await db.sheetPhoto(added), [9]);
    await db.deleteSheet(added);
    expect(await db.select(db.sheetPhotos).get(), isEmpty);
  });

  group('a v3 database', () {
    Future<void> expectUpgraded(AppDb db) async {
      expect(db.schemaVersion, 11);
      final scanned = (await db.getQuiz(3))!, never = (await db.getQuiz(4))!;
      expect(scanned.passPercent, 75); // the old constant, so old quizzes keep their grades
      expect(never.passPercent, 75);
      expect(scanned.printedAt, isNotNull);
      expect(scanned.keyJson, '{"questions":{}}');
      expect(await db.classesOf(3), [1, 2]); // distinct: Period 1 has two sheets
      expect(await db.classesOf(4), isEmpty);
      final sheets = await db.sheetsFor(3, withCrop: true);
      expect(sheets, hasLength(3));
      expect(sheets.first.responsesJson, '{"q1":"A"}');
      expect(sheets.first.nameCrop, [1, 2, 3]);
      expect(await db.sheetPhoto(sheets.first.id), [9]);
      expect((await db.allClassLists()).map((c) => c.name), ['Period 1', 'Period 2', 'Period 3']);
      expect((await db.studentsIn(1)).single.name, 'Ada');
      expect(await db.getPref('theme'), 'dark');

      // the upgraded file deletes like a new one: its foreign keys cascade
      await db.deleteClassList(2);
      expect((await db.sheetsFor(3)).map((s) => s.classListId), [1, 1]);
      expect((await db.select(db.sheetPhotos).get()).map((p) => p.sheetId), [sheets.first.id]);
      expect((await db.select(db.quizClasses).get()).map((c) => c.classListId), [1]);
      await db.deleteQuiz(3);
      expect(await db.getQuiz(3), isNull);
      expect(await db.getQuiz(4), isNotNull);
      expect(await db.select(db.sheetPhotos).get(), isEmpty);
      expect(await db.select(db.quizClasses).get(), isEmpty);
    }

    test('upgrades to v4: quizzes get pass mark 75 and their scanned classes, nothing is lost', () async {
      final file = await _oldFile(3, _v3);
      final db = AppDb.open(file);
      addTearDown(db.close);
      await expectUpgraded(db);
    });

    test('restored as a backup, it is accepted and goes through the same upgrade', () async {
      final file = await _oldFile(3, _v3);
      final phone = AppDb.memory();
      expect(await phone.backupContents(file.path), isNotNull);
      await phone.close(); // as restoreDbProvider does before it opens the backup
      final db = AppDb.open(file); // restoreDbProvider swaps the file in and opens it like this
      addTearDown(db.close);
      await expectUpgraded(db);
    });

    test('an upgraded file makes a backup that a new phone accepts', () async {
      final file = await _oldFile(3, _v3);
      final db = AppDb.open(file);
      addTearDown(db.close);
      await db.getQuiz(3); // opening runs the migrations
      final copy = '${file.path}.backup';
      await db.backupTo(copy);
      expect(await db.backupContents(copy), isNotNull);
    });
  });

  group('v8 upgrades to v9: changed_at, kept by triggers', () {
    Future<AppDb> opened() async {
      final db = AppDb.open(await _oldFile(8, _v8));
      addTearDown(db.close);
      return db;
    }

    Future<Map<int, Object?>> changed(AppDb db, String table) async =>
        {for (final r in await db.customSelect('SELECT id, changed_at FROM $table').get()) r.read<int>('id'): r.data['changed_at']};

    test('the version is 9 and every quiz is backfilled with the later of its creation and its newest sheet', () async {
      final db = await opened();
      expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
      expect(await changed(db, 'quizzes'), {3: 1700002000, 4: 1700003000});
    });

    test('a class gets the latest of its students\' dates and its sheets; a class with none stays NULL', () async {
      final db = await opened();
      expect(await changed(db, 'class_lists'), {1: 1700001500, 2: 1700002000, 3: null});
    });

    test('the backfill is not its own change: nothing is stamped with now', () async {
      final db = await opened();
      expect((await changed(db, 'class_lists'))[3], isNull);
      expect((await changed(db, 'quizzes')).values.every((v) => (v as int) < 1800000000), isTrue);
    });

    test('the triggers are all there, by the names AppDb lists, and a fresh database has the same', () async {
      final names = {for (final t in AppDb.triggers) RegExp(r'CREATE TRIGGER IF NOT EXISTS (\w+)').firstMatch(t)!.group(1)!};
      expect(names, hasLength(14));
      Future<Set<String>> inDb(AppDb db) async =>
          {for (final r in await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'").get()) r.read<String>('name')};
      expect(await inDb(await opened()), names);
      final fresh = AppDb.memory();
      addTearDown(fresh.close);
      expect(await inDb(fresh), names);
    });

    test('the data survives, and a new student changes his class from then on', () async {
      final db = await opened();
      expect(await db.marksFor(3), {1: 'excused'});
      await db.customStatement('UPDATE class_lists SET changed_at = 5 WHERE id = 3');
      await db.addStudent(classListId: 3, studentId: '999', name: 'New');
      expect((await changed(db, 'class_lists'))[3], greaterThan(1700000000));
    });
  });

  test('v10 (1.1.0) upgrades to v11 with all data: every quiz has one set, every sheet is Set A', () async {
    final file = await _oldFile(10, _v10);
    final phone = AppDb.memory();
    addTearDown(phone.close);
    expect(await phone.backupContents(file.path), isNotNull);
    final db = AppDb.open(file);
    addTearDown(db.close);
    expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
    expect(await db.allSets(), isEmpty);
    final sheets = [...await db.sheetsFor(3), ...await db.sheetsFor(4)];
    expect(sheets, hasLength(2));
    expect(sheets.map((s) => s.setLetter), everyElement(isNull));
    expect((await db.allQuizzes()).map((q) => q.keySheetAt), everyElement(isNull));
    expect(await db.marksFor(3), {1: 'excused'});
    await db.setSetCount(3, 2); // and the new table and its triggers work
    expect((await db.setsOf(3)).single.letter, 'B');
  });

  test('v9 upgrades to v10 with all data: every sheet is scanned, not typed', () async {
    final db = AppDb.open(await _oldFile(9, _v9));
    addTearDown(db.close);
    expect(await db.marksFor(3), {1: 'excused'});
    expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
    final sheets = [...await db.sheetsFor(3), ...await db.sheetsFor(4)];
    expect(sheets, hasLength(2));
    expect(sheets.map((s) => (s.typed, s.typedScore, s.typedReason)), everyElement((false, null, null)));
  });

  test('v7 upgrades to v8 with all data: nobody has an addedAt, and a new student gets one', () async {
    final file = await _oldFile(7, _v7);
    final phone = AppDb.memory();
    addTearDown(phone.close);
    expect(await phone.backupContents(file.path), isNotNull);
    final db = AppDb.open(file);
    addTearDown(db.close);
    expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
    expect((await db.allStudents(includeRemoved: true)).map((s) => (s.name, s.addedAt, s.leftAt, s.backAt)), [('Ada', null, null, null), ('Ben', null, null, null)]);
    expect(await db.marksFor(3), {1: 'excused'});
    final id = await db.addStudent(classListId: 1, studentId: '777', name: 'New');
    expect((await db.studentsIn(1)).singleWhere((s) => s.id == id).addedAt, isNotNull);
  });

  test('v6 upgrades to v7 with all data: no retakes, no marks, the same sheets', () async {
    final file = await _oldFile(6, _v6);
    final db = AppDb.open(file);
    addTearDown(db.close);
    expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
    for (final q in await db.allQuizzes()) {
      expect((q.retakeOf, q.retakeRule), (null, null));
      expect(await db.retakesOf(q.id), isEmpty);
    }
    expect(await db.select(db.studentMarks).get(), isEmpty);
    expect(await db.allClassLists(), hasLength(2));
    expect((await db.sheetsFor(3)).map((s) => s.studentRowId), [1, null]);
    // the new table works, and goes with its quiz
    await db.into(db.studentMarks).insert(StudentMarksCompanion.insert(quizId: 3, studentRowId: 1, mark: 'excused'));
    expect(await db.marksFor(3), {1: 'excused'});
    await db.deleteQuiz(3);
    expect(await db.select(db.studentMarks).get(), isEmpty);
  });

  test('a v6 file is a backup this version accepts, and a v7 one is too', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    expect(await db.backupContents((await _oldFile(6, _v6)).path), isNotNull);
    final v7 = AppDb.open(await _oldFile(6, _v6));
    addTearDown(v7.close);
    await v7.getQuiz(3); // opens, and upgrades
    final copy = File('${(await _oldFile(6, _v6)).path}.v7');
    await v7.backupTo(copy.path);
    expect(await db.backupContents(copy.path), isNotNull);
  });

  test('v5 upgrades to v6 with all data: no student removed, no sheet moved', () async {
    final file = await _oldFile(5, _v5);
    final db = AppDb.open(file);
    addTearDown(db.close);
    expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
    expect(await db.allClassLists(), hasLength(2));
    final students = await db.allStudents(includeRemoved: true);
    expect(students.map((s) => s.name), ['Ada', 'Ben']);
    expect(students.map((s) => s.removedAt), [null, null]);
    final sheets = await db.sheetsFor(3);
    expect(sheets.map((s) => s.studentRowId), [1, null]);
    expect(sheets.map((s) => s.movedFrom), [null, null]);
    expect((await db.sheetsOfClass(1)).single.movedFrom, isNull);
    expect(sheets.first.responsesJson, '{"q1":"A"}');
    expect(await db.sheetPhoto(sheets.first.id), [9]);
  });

  test('v4 upgrades through v5 and v6 with all data, colour null', () async {
    final file = await _oldFile(4, _v4);
    final db = AppDb.open(file);
    addTearDown(db.close);
    expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
    final classes = await db.allClassLists();
    expect(classes.map((c) => c.name), ['Period 1', 'Period 2']);
    expect(classes.map((c) => c.color), [null, null]);
    final scanned = (await db.getQuiz(3))!;
    expect(scanned.passPercent, 60); // not touched: only the v3 step sets 75
    expect((await db.getQuiz(4))!.passPercent, 70);
    expect(scanned.keyJson, '{"questions":{}}');
    expect(scanned.printedAt, isNotNull);
    expect(await db.classesOf(3), [1, 2]);
    expect(await db.classesOf(4), [2]);
    final sheets = await db.sheetsFor(3, withCrop: true);
    expect(sheets, hasLength(2));
    expect(sheets.first.responsesJson, '{"q1":"A"}');
    expect(sheets.first.nameCrop, [1, 2, 3]);
    expect(await db.sheetPhoto(sheets.first.id), [9]);
    expect((await db.studentsIn(1)).single.studentId, '004217');
    expect(await db.getPref('theme'), 'dark');
  });

  group('class colours', () {
    late AppDb db;
    setUp(() => db = AppDb.memory());
    tearDown(() => db.close());

    test('a class is saved with its colour, and a rename can change or keep it', () async {
      final id = await db.addClassList('A', color: '#123ABC');
      expect((await db.getClassList(id)).color, '#123ABC');
      await db.renameClassList(id, 'B');
      expect((await db.getClassList(id)).color, '#123ABC');
      await db.renameClassList(id, 'C', color: '#3E8E5E');
      expect((await db.getClassList(id)).name, 'C');
      expect((await db.getClassList(id)).color, '#3E8E5E');
    });

    for (final bad in ['', '#12', '123ABC', '#12345G', '#123ABCD', 'red']) {
      test('"$bad" cannot be saved', () async {
        await expectLater(db.addClassList('A', color: bad), throwsArgumentError);
        expect(await db.allClassLists(), isEmpty);
        final id = await db.addClassList('A');
        await expectLater(db.renameClassList(id, 'B', color: bad), throwsArgumentError);
        expect((await db.getClassList(id)).name, 'A');
      });
    }
  });

  group('an upgrade is all or nothing', () {
    Future<void> expectAllThere(AppDb db, int classesOf3, {bool oldPassMarks = true}) async {
      expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, 11);
      expect((await db.allClassLists()).map((c) => c.color).toSet(), {null});
      if (oldPassMarks) {
        for (final q in await db.allQuizzes()) {
          expect(q.passPercent, 75);
        }
      }
      expect((await db.getQuiz(3))!.name, isNotEmpty);
      expect(await db.classesOf(3), hasLength(classesOf3));
      expect(await db.sheetsFor(3), isNotEmpty);
      expect((await db.studentsIn(1)).single.name, 'Ada');
      await db.setPref('a', 'b');
    }

    for (final (version, sql, quizCount, classes) in [(1, _v1, 2, 1), (2, _v2, 1, 1), (3, _v3, 2, 2)]) {
      test('a v$version upgrade that fails in the backfill leaves a file the next launch upgrades', () async {
        // Wrong-shaped, so creating it is a no-op and the backfill at the very end fails.
        final file = await _oldFile(version, '$sql; CREATE TABLE quiz_classes (x)');
        var db = AppDb.open(file);
        await expectLater(db.getQuiz(3), throwsA(anything));
        await db.close();

        await _onOldFile(file, version, 'DROP TABLE quiz_classes');
        db = AppDb.open(file);
        addTearDown(db.close);
        await expectAllThere(db, classes);
        expect(await db.allQuizzes(), hasLength(quizCount));
      });

      test('a v$version phone killed right after the upgrade does not upgrade twice', () async {
        final file = await _oldFile(version, sql);
        final killed = _KilledAfterUpgrade(file);
        await expectLater(killed.getQuiz(3), throwsStateError);
        await killed.close();

        final db = AppDb.open(file);
        addTearDown(db.close);
        await expectAllThere(db, classes);
      });
    }

    for (final (version, sql, quizCount, classes) in [(1, _v1, 2, 1), (2, _v2, 1, 1), (3, _v3, 2, 2), (4, _v4, 2, 2)]) {
      test('a v$version upgrade that fails adding the colour leaves a file the next launch upgrades', () async {
        // Already there, so the last step of the upgrade fails with "duplicate column".
        final file = await _oldFile(version, '$sql; ALTER TABLE class_lists ADD COLUMN color TEXT NULL');
        var db = AppDb.open(file);
        await expectLater(db.getQuiz(3), throwsA(anything));
        await db.close();

        // The retry only works if nothing stuck: a kept v4 step or version would fail or skip the upgrade below.
        await _onOldFile(file, version, 'ALTER TABLE class_lists DROP COLUMN color');
        db = AppDb.open(file);
        addTearDown(db.close);
        await expectAllThere(db, classes, oldPassMarks: version < 4);
        expect(await db.allQuizzes(), hasLength(quizCount));
      });
    }

    test('a v4 phone killed right after the upgrade does not upgrade twice', () async {
      final file = await _oldFile(4, _v4);
      final killed = _KilledAfterUpgrade(file);
      await expectLater(killed.getQuiz(3), throwsStateError);
      await killed.close();

      final db = AppDb.open(file);
      addTearDown(db.close);
      await expectAllThere(db, 2, oldPassMarks: false);
    });
  });

  group('what a backup holds', () {
    late Directory dir;
    late AppDb phone;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('bl_backup');
      phone = AppDb.memory();
    });
    tearDown(() async {
      await phone.close();
      dir.deleteSync(recursive: true);
    });

    /// A current database file, changed by hand with [statements].
    Future<String> file(List<String> statements) async {
      final path = '${dir.path}/backup.sqlite';
      final db = AppDb.open(File(path));
      await _quiz(db, 1);
      await _quiz(db, 2);
      final list = await db.addClassList('A');
      await db.addSheet(quizId: 1, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      for (final s in statements) {
        await db.customStatement(s);
      }
      await db.close();
      return path;
    }

    test('counts its quizzes and sheets', () async {
      final held = await phone.backupContents(await file([]));
      expect(held?.quizzes, 2);
      expect(held?.sheets, 1);
    });

    test('a v3 file without sheet_photos is refused', () async {
      expect(await phone.backupContents(await file(['DROP TABLE sheet_photos', 'PRAGMA user_version = 3'])), isNull);
    });

    test('a v2 file without prefs is refused', () async {
      expect(await phone.backupContents(await file(['DROP TABLE prefs', 'DROP TABLE sheet_photos', 'PRAGMA user_version = 2'])), isNull);
    });

    test('a v4 file without quiz_classes is refused', () async {
      expect(await phone.backupContents(await file(['DROP TABLE quiz_classes'])), isNull);
    });

    test('a v5 file whose classes have no colour column is refused', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE class_lists DROP COLUMN color'])), isNull);
    });

    test('a v8 file without added_at is refused', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE students DROP COLUMN added_at'])), isNull);
    });

    for (final column in ['left_at', 'back_at']) {
      test('a v8 file without $column is refused', () async {
        expect(await phone.backupContents(await file(['ALTER TABLE students DROP COLUMN $column'])), isNull);
      });
    }

    test('a v7 file is not asked for what v8 added', () async {
      expect(
          await phone.backupContents(await file([
            'ALTER TABLE students DROP COLUMN added_at',
            'ALTER TABLE students DROP COLUMN left_at',
            'ALTER TABLE students DROP COLUMN back_at',
            'PRAGMA user_version = 7'
          ])),
          isNotNull);
    });

    test('a v7 file without student_marks is refused', () async {
      expect(await phone.backupContents(await file(['DROP TABLE student_marks'])), isNull);
    });

    test('a v7 file without retake_of is refused', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE quizzes DROP COLUMN retake_of'])), isNull);
    });

    test('a v7 file without retake_rule is refused', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE quizzes DROP COLUMN retake_rule'])), isNull);
    });

    test('a v6 file without the removed-student column is refused', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE students DROP COLUMN removed_at'])), isNull);
    });

    test('a v6 file without the moved-sheet column is refused', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE sheets DROP COLUMN moved_from'])), isNull);
    });

    test('a v5 file is not asked for what v6 added', () async {
      expect(
          await phone.backupContents(
              await file(['ALTER TABLE students DROP COLUMN added_at', 'ALTER TABLE students DROP COLUMN left_at', 'ALTER TABLE students DROP COLUMN back_at', 'ALTER TABLE students DROP COLUMN removed_at', 'ALTER TABLE sheets DROP COLUMN moved_from', 'PRAGMA user_version = 5'])),
          isNotNull);
    });

    test('a v4 file is not asked for what v5 added', () async {
      expect(await phone.backupContents(await file(['ALTER TABLE class_lists DROP COLUMN color', 'PRAGMA user_version = 4'])), isNotNull);
    });

    test('a v2 file is not asked for what v3 added', () async {
      expect(await phone.backupContents(await file(['DROP TABLE sheet_photos', 'DROP TABLE quiz_classes', 'PRAGMA user_version = 2'])), isNotNull);
    });

    test('a table listed in the file that cannot be read is refused', () async {
      final path = await file([
        'DROP TABLE sheet_photos',
        'PRAGMA writable_schema = ON',
        "INSERT INTO sqlite_master (type, name, tbl_name, rootpage, sql) "
            "VALUES ('table', 'sheet_photos', 'sheet_photos', 0, 'CREATE VIRTUAL TABLE sheet_photos USING gone(x)')",
      ]);
      expect(await phone.backupContents(path), isNull);
    });

    test('a file locked by another connection is an error, not "not a backup"', () async {
      final path = await file([]);
      final holder = AppDb.open(File(path));
      addTearDown(holder.close);
      await holder.customStatement('BEGIN EXCLUSIVE');
      await expectLater(phone.backupContents(path), throwsA(anything));
      await holder.customStatement('COMMIT');
      expect(await phone.backupContents(path), isNotNull);
    });

    test('a file that cannot be opened is an error, not "not a backup"', () async {
      await expectLater(phone.backupContents('${dir.path}/no/such/file'), throwsA(anything));
    });

    test('a DETACH that throws does not change the answer or block the next check', () async {
      final path = await file([]);
      await phone.customStatement('BEGIN'); // sqlite refuses DETACH inside a transaction
      expect(await phone.backupContents(path), isNotNull);
      await phone.customStatement('COMMIT');
      expect(await phone.backupContents(path), isNotNull);
    });
  });

  group('schema v4', () {
    late AppDb db;
    late int a, b;

    setUp(() async {
      db = AppDb.memory();
      addTearDown(db.close);
      a = await db.addClassList('A');
      b = await db.addClassList('B');
    });

    Future<int> sheet(int quiz, int list, {int? student, List<int>? photo}) => db.addSheet(
        quizId: quiz,
        classListId: list,
        studentRowId: student,
        responsesJson: '{"student_id":"004217"}',
        flagsJson: '[]',
        resolvedJson: '{}',
        photo: photo == null ? null : Uint8List.fromList(photo));

    Future<int> sheetWithId(int quiz, int list, String read) => db.addSheet(
        quizId: quiz, classListId: list, responsesJson: '{"student_id":"$read"}', flagsJson: '[]', resolvedJson: '{}');

    test('a new quiz starts at a 70% pass mark, and it can change', () async {
      final id = await createQuiz(db, _spec);
      expect((await db.getQuiz(id))!.passPercent, 70);
      await db.setPassPercent(id, 80);
      expect((await db.getQuiz(id))!.passPercent, 80);
    });

    test('a pass mark outside 1..100 is refused', () async {
      final id = await createQuiz(db, _spec);
      for (final bad in [0, -1, 101]) {
        await expectLater(db.setPassPercent(id, bad), throwsArgumentError);
      }
      expect((await db.getQuiz(id))!.passPercent, 70);
      await db.setPassPercent(id, 1);
      await db.setPassPercent(id, 100);
      expect((await db.getQuiz(id))!.passPercent, 100);
    });

    test('setQuizClasses replaces the classes of that quiz only', () async {
      final one = await createQuiz(db, _spec), two = await createQuiz(db, _spec);
      await db.setQuizClasses(one, [a, b]);
      await db.setQuizClasses(two, [a]);
      expect(await db.classesOf(one), [a, b]);
      await db.setQuizClasses(one, [b]);
      expect(await db.classesOf(one), [b]);
      expect(await db.classesOf(two), [a]);
    });

    test('setQuizClasses keeps a class that still has sheets', () async {
      final id = await createQuiz(db, _spec);
      await sheet(id, a);
      await db.setQuizClasses(id, [b]);
      expect(await db.classesOf(id), [a, b]);
      await db.setQuizClasses(id, []);
      expect(await db.classesOf(id), [a]);
    });

    test('a sheet scanned for an unassigned class puts that class on the quiz', () async {
      final id = await createQuiz(db, _spec);
      await db.setQuizClasses(id, [a]);
      await sheet(id, b);
      await sheet(id, b); // already assigned: no error, no second row
      await sheet(id, a);
      expect(await db.classesOf(id), [a, b]);
    });

    test('deleteQuiz removes its sheets and photos and nothing else', () async {
      final gone = await createQuiz(db, _spec), kept = await createQuiz(db, _spec);
      await db.setQuizClasses(gone, [a]);
      await db.setQuizClasses(kept, [a]);
      await sheet(gone, a, photo: [1]);
      final keptSheet = await sheet(kept, a, photo: [2]);
      await db.deleteQuiz(gone);
      expect(await db.getQuiz(gone), isNull);
      expect(await db.sheetsFor(gone), isEmpty);
      expect(await db.classesOf(gone), isEmpty);
      expect((await db.select(db.sheetPhotos).get()).map((p) => p.sheetId), [keptSheet]);
      expect((await db.sheetsFor(kept)).single.id, keptSheet);
      expect(await db.classesOf(kept), [a]);
      expect(await db.allClassLists(), hasLength(2));
    });

    test('deleteClassList keeps the quiz and other classes\' sheets', () async {
      final id = await createQuiz(db, _spec);
      final ada = await db.addStudent(classListId: a, studentId: '1', name: 'Ada');
      final bea = await db.addStudent(classListId: b, studentId: '2', name: 'Bea');
      await sheet(id, a, student: ada, photo: [1]);
      final kept = await sheet(id, b, student: bea, photo: [2]);
      final other = await createQuiz(db, _spec); // shares both classes
      await sheet(other, a, student: ada, photo: [3]);
      final otherKept = await sheet(other, b, student: bea);
      await db.deleteClassList(a);
      expect(await db.getQuiz(other), isNotNull);
      expect(await db.classesOf(other), [b]);
      expect((await db.sheetsFor(other)).single.id, otherKept);
      expect(await db.getQuiz(id), isNotNull);
      expect(await db.classesOf(id), [b]);
      expect((await db.sheetsFor(id)).single.id, kept);
      expect((await db.sheetsFor(id)).single.studentRowId, bea);
      expect((await db.select(db.sheetPhotos).get()).map((p) => p.sheetId), [kept]);
      expect((await db.allClassLists()).map((c) => c.id), [b]);
      expect((await db.allStudents()).map((s) => s.id), [bea]);
    });

    test('removed_student_keeps_sheets', () async {
      final id = await createQuiz(db, _spec);
      final ada = await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
      final other = await db.addStudent(classListId: a, studentId: '2', name: 'Bea');
      final kept = await sheet(id, a, student: ada, photo: [1]);
      final untouched = await sheet(id, a, student: other);
      final before = (await sheetViews(db, (await db.getQuiz(id))!)).first.toCheck;
      await db.removeStudent(ada);
      expect((await db.studentsIn(a)).map((s) => s.id), [other]);
      expect((await db.studentsIn(a, includeRemoved: true)).map((s) => s.id), [ada, other]);
      expect((await db.allStudents()).map((s) => s.id), [other]);
      expect((await db.allStudents(includeRemoved: true)).map((s) => s.id), [ada, other]);
      final rows = await db.sheetsFor(id);
      expect(rows.map((r) => r.id), [kept, untouched]);
      expect(rows.map((r) => r.studentRowId), [ada, other]);
      expect(await db.sheetPhoto(kept), [1]);
      final view = (await sheetViews(db, (await db.getQuiz(id))!)).first;
      expect(view.student?.name, 'Ada');
      expect(view.toCheck, before);
      expect((await db.customSelect('SELECT removed_at FROM students WHERE id = ?', variables: [Variable(ada)]).getSingle()).data.values.single, isNotNull);
    });

    test('adding_same_id_restores', () async {
      final ada = await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
      await db.removeStudent(ada);
      final back = await db.addStudent(classListId: a, studentId: '004217', name: 'Ada Reyes');
      expect(back, ada);
      final all = await db.studentsIn(a, includeRemoved: true);
      expect(all, hasLength(1));
      expect((all.single.name, all.single.removedAt), ('Ada Reyes', null));
      expect(await db.studentsIn(a), hasLength(1));
    });

    test('addStudents: one call adds, restores and matches the class\'s unmatched sheets, once (review finding 8)', () async {
      final id = await createQuiz(db, _spec);
      final gone = await db.addStudent(classListId: a, studentId: '000003', name: 'Cy');
      await db.removeStudent(gone);
      final s1 = await sheetWithId(id, a, '000001');
      final s3 = await sheetWithId(id, a, '000003');
      final ids = await db.addStudents(a, [
        (studentId: '000001', name: 'Ada'),
        (studentId: '000002', name: 'Bea'),
        (studentId: '000003', name: 'Cy Returned'),
      ]);
      expect(ids[2], gone); // the removed student comes back as the same row
      expect(await db.studentsIn(a), hasLength(3));
      final rows = {for (final r in await db.sheetsFor(id)) r.id: r.studentRowId};
      expect(rows, {s1: ids[0], s3: gone});
      expect((await db.studentsIn(a)).map((s) => s.name), containsAll(['Ada', 'Bea', 'Cy Returned']));
    });

    test('adding a live student\'s ID again still fails, and a removed one in another class does not come back', () async {
      final ada = await db.addStudent(classListId: a, studentId: '1', name: 'Ada');
      await expectLater(db.addStudent(classListId: a, studentId: '1', name: 'Again'), throwsA(anything));
      await db.removeStudent(ada);
      final other = await db.addStudent(classListId: b, studentId: '1', name: 'Ada B');
      expect(other, isNot(ada));
      expect(await db.studentsIn(a), isEmpty);
    });

    test('update_to_taken_id_throws', () async {
      final ada = await db.addStudent(classListId: a, studentId: '1', name: 'Ada');
      final bea = await db.addStudent(classListId: a, studentId: '2', name: 'Bea');
      final cy = await db.addStudent(classListId: a, studentId: '3', name: 'Cy');
      await db.removeStudent(cy);
      await expectLater(
          db.updateStudent(ada, name: 'Ada', studentId: '2'),
          throwsA(isA<StudentIdTaken>().having((e) => e.name, 'name', 'Bea').having((e) => e.removed, 'removed', false)));
      await expectLater(
          db.updateStudent(ada, name: 'Ada', studentId: '003'), // leading zeros do not make a different student
          throwsA(isA<StudentIdTaken>().having((e) => e.name, 'name', 'Cy').having((e) => e.removed, 'removed', true)));
      expect((await db.studentsIn(a)).firstWhere((s) => s.id == ada).studentId, '1');
      await db.updateStudent(bea, name: 'Bea Cruz', studentId: '2'); // its own ID is not taken
      await db.updateStudent(ada, name: 'Ada B', studentId: '9');
      expect((await db.studentsIn(a)).map((s) => (s.name, s.studentId)), containsAll([('Ada B', '9'), ('Bea Cruz', '2')]));
    });

    test('editing an ID to the one an unmatched sheet reads takes it, but not on a quiz they already have', () async {
      final q1 = await createQuiz(db, _spec);
      final q2 = await createQuiz(db, _spec);
      final ada = await db.addStudent(classListId: a, studentId: '1', name: 'Ada');
      final mine = await sheet(q2, a, student: ada);
      final loose1 = await sheet(q1, a); // reads 004217
      final loose2 = await sheet(q2, a); // a rescan of a quiz Ada has
      await db.updateStudent(ada, name: 'Ada', studentId: '004217');
      final rows = {for (final r in [...await db.sheetsFor(q1), ...await db.sheetsFor(q2)]) r.id: r.studentRowId};
      expect(rows, {loose1: ada, mine: ada, loose2: null});
    });

    test('adding a removed student back does not take a rescan of a quiz they already have a sheet for', () async {
      final id = await createQuiz(db, _spec);
      final ada = await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
      final first = await sheet(id, a, student: ada);
      await db.removeStudent(ada);
      final rescan = await sheet(id, a); // the same paper, scanned again: unmatched, reads 004217
      final other = await createQuiz(db, _spec);
      final onOther = await sheet(other, a); // no sheet of hers on this quiz yet: it is hers
      await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
      final rows = {for (final r in [...await db.sheetsFor(id), ...await db.sheetsFor(other)]) r.id: r.studentRowId};
      expect(rows, {first: ada, rescan: null, onOther: ada});
    });

    test('a removed student comes back by the ID as spreadsheets drop its zeros', () async {
      final ada = await db.addStudent(classListId: a, studentId: '004217', name: 'Ada');
      await db.removeStudent(ada);
      expect(await db.addStudent(classListId: a, studentId: '4217', name: 'Ada R'), ada);
      expect((await db.studentsIn(a, includeRemoved: true)).single.studentId, '004217');
    });

    test('delete_class_removes_all', () async {
      final id = await createQuiz(db, _spec);
      final ada = await db.addStudent(classListId: a, studentId: '1', name: 'Ada');
      await db.addStudent(classListId: a, studentId: '2', name: 'Bea');
      await sheet(id, a, student: ada, photo: [1]);
      await db.removeStudent(ada);
      await db.deleteClassList(a);
      expect(await db.allStudents(includeRemoved: true), isEmpty);
      expect(await db.sheetsFor(id), isEmpty);
    });

    test('setSheetClass moves the sheet, puts the class on the quiz, and links the student or none', () async {
      final id = await createQuiz(db, _spec);
      final ada = await db.addStudent(classListId: a, studentId: '1', name: 'Ada');
      final bea = await db.addStudent(classListId: b, studentId: '2', name: 'Bea');
      final s1 = await sheet(id, a, student: ada);
      final s2 = await sheet(id, a, student: ada);
      await db.setSheetClass(s1, b, studentRowId: bea);
      await db.setSheetClass(s2, b);
      final rows = {for (final r in await db.sheetsFor(id)) r.id: r};
      expect((rows[s1]!.classListId, rows[s1]!.studentRowId), (b, bea));
      expect((rows[s2]!.classListId, rows[s2]!.studentRowId), (b, null));
      expect(await db.classesOf(id), [a, b]);
    });

    test('addSheet records where a moved sheet came from, and sheetsOfClass shows it', () async {
      final id = await createQuiz(db, _spec);
      final moved = await db.addSheet(
          quizId: id, classListId: a, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}', movedFrom: 'class');
      final plain = await sheet(id, a);
      expect({for (final r in await db.sheetsFor(id)) r.id: r.movedFrom}, {moved: 'class', plain: null});
      expect({for (final r in await db.sheetsOfClass(a)) r.id: r.movedFrom}, {moved: 'class', plain: null});
    });

    test('duplicateQuiz copies key, pass mark and classes, not sheets', () async {
      final id = await createQuiz(db, _spec, quizDate: DateTime(2026, 11, 10));
      await db.setKey(id, jsonEncode({'template_id': id, 'questions': {'q1': {'answer': 'A'}}}));
      await db.setPassPercent(id, 60);
      await db.setQuizClasses(id, [a, b]);
      await sheet(id, a);
      await db.markPrinted(id);
      final original = (await db.getQuiz(id))!;

      final copyId = await db.duplicateQuiz(id, name: 'Quiz (copy)');
      expect(copyId, isNot(id));
      // A marker's block and place are checked each against their own kind: a high may equal the original's low.
      expect(copyId ~/ 250, isNot(id ~/ 250));
      expect(copyId % 250, isNot(id % 250));
      final copy = (await db.getQuiz(copyId))!;
      expect(copy.name, 'Quiz (copy)');
      expect(copy.passPercent, 60);
      expect(copy.printedAt, isNull);
      expect(await db.classesOf(copyId), [a, b]);
      expect(await db.sheetsFor(copyId), isEmpty);

      // printed sheets carry the id in their markers, so everything naming the quiz must follow it
      expect(templateOf(copy).id, copyId);
      expect(specOf(copy), {..._spec, 'name': 'Quiz (copy)'});
      expect(jsonDecode(copy.templateJson)['name'], 'Quiz (copy)');
      final key = jsonDecode(copy.keyJson!);
      expect(key['template_id'], copyId);
      expect(key['questions'], {'q1': {'answer': 'A'}});

      // the original is untouched
      expect((await db.getQuiz(id))!.templateJson, original.templateJson);
      expect((await db.getQuiz(id))!.keyJson, original.keyJson);
      expect(await db.sheetsFor(id), hasLength(1));
    });

    test('duplicateQuiz works on a quiz with no key and on an old template with no spec', () async {
      final id = await createQuiz(db, _spec);
      final noKey = (await db.getQuiz(await db.duplicateQuiz(id, name: 'No key')))!;
      expect(noKey.keyJson, isNull);

      await _quiz(db, 900, name: 'Old'); // its template has no spec
      final copyId = await db.duplicateQuiz(900, name: 'Old 2');
      expect(jsonDecode((await db.getQuiz(copyId))!.templateJson), {'id': copyId, 'name': 'Old 2'});
    });

    group('a deleted quiz\'s template id is never used again: its printed sheets are still out there', () {
      /// Ids the phone would hand out next, from many seeds.
      Future<Set<int>> nextIds() async => {
            for (var seed = 0; seed < 300; seed++) await (() async {
              db.random = Random(seed);
              return db.nextTemplateId();
            })()
          };

      test('delete them all: none of their ids comes back', () async {
        final gone = [for (var i = 0; i < 20; i++) await createQuiz(db, _spec)];
        for (final id in gone) {
          await db.deleteQuiz(id);
        }
        expect(await db.allQuizzes(), isEmpty);
        expect(await nextIds(), isNot(anyElement(isIn(gone))));
      });

      test('duplicateQuiz after a delete gets a new id', () async {
        final kept = await createQuiz(db, _spec), gone = await createQuiz(db, _spec);
        await db.deleteQuiz(gone);
        for (var seed = 0; seed < 100; seed++) {
          db.random = Random(seed);
          final copy = await db.duplicateQuiz(kept, name: 'Copy');
          expect(copy, isNot(anyOf(gone, kept)));
          await db.deleteQuiz(copy); // keep the high and low values free for the next try
        }
      });

      test('a delete that fails retires nothing', () async {
        final id = await createQuiz(db, _spec);
        await db.customStatement('CREATE TRIGGER no_delete BEFORE DELETE ON quizzes BEGIN SELECT RAISE(ABORT, \'no\'); END');
        await expectLater(db.deleteQuiz(id), throwsA(anything));
        expect(await db.getPref('used_template_ids'), isNull);
      });
    });

    test('duplicateQuiz of a quiz that is gone throws and adds nothing', () async {
      final kept = await createQuiz(db, _spec);
      await expectLater(db.duplicateQuiz(404, name: 'x'), throwsStateError);
      expect((await db.allQuizzes()).map((q) => q.id), [kept]);
      expect(await db.classesOf(kept + 1), isEmpty);
    });
  });

  test('a sheet\'s photo is kept with it across a reopen and deleted with it', () async {
    final dir = Directory.systemTemp.createTempSync('bl_photo');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/app.sqlite');
    var db = AppDb.open(file);
    await _quiz(db, 7);
    final list = await db.addClassList('Period 3');
    Future<int> add(List<int>? photo) => db.addSheet(
        quizId: 7,
        classListId: list,
        responsesJson: '{}',
        flagsJson: '[]',
        resolvedJson: '{}',
        photo: photo == null ? null : Uint8List.fromList(photo));
    final a = await add([1, 2]), b = await add([3]), none = await add(null);
    await db.close();

    db = AppDb.open(file);
    addTearDown(db.close);
    expect(await db.sheetPhoto(a), [1, 2]);
    expect(await db.sheetPhoto(b), [3]);
    expect(await db.sheetPhoto(none), isNull);

    await db.deleteSheet(a);
    expect(await db.sheetPhoto(a), isNull);
    expect(await db.sheetPhoto(b), [3]); // the other sheet's photo is untouched
    expect((await db.select(db.sheetPhotos).get()).map((p) => p.sheetId), [b]);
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

  test('setQuizClasses skips a class deleted while the quiz form was open', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final kept = await db.addClassList('Kept');
    final gone = await db.addClassList('Gone');
    await db.addQuiz(id: 1, name: 'Q', templateJson: '{}');
    await db.deleteClassList(gone);
    await db.setQuizClasses(1, [kept, gone]);
    expect(await db.classesOf(1), [kept]);
  });
}
