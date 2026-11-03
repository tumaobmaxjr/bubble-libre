import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/data/db.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _quiz(AppDb db, int id, {String name = 'Quiz'}) =>
    db.addQuiz(id: id, name: name, templateJson: jsonEncode({'id': id, 'name': name}));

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

  test('a printed quiz cannot be edited; copyQuiz gives a new id', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    await _quiz(db, 10, name: 'Unit 4');
    await db.updateQuiz(10, name: 'Unit 4b', templateJson: jsonEncode({'id': 10}));
    expect((await db.getQuiz(10))!.name, 'Unit 4b');

    await db.markPrinted(10);
    expect(() => db.updateQuiz(10, name: 'x', templateJson: '{}'), throwsStateError);

    final copy = await db.copyQuiz(10);
    expect(copy.id, 11);
    expect(copy.printedAt, isNull);
    expect(jsonDecode(copy.templateJson)['id'], 11);
    await db.updateQuiz(copy.id, name: 'Unit 4c', templateJson: copy.templateJson);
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
}
