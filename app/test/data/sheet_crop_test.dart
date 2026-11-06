import 'dart:typed_data';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lists leave out the name crop; only the check and sheet screens load it (review finding 5)', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    final quiz = await createQuiz(db, {
      'name': 'Q',
      'paper': 'a4',
      'student_id_digits': 6,
      'sections': [{'type': 'options', 'options': 4, 'count': 3}],
    });
    final list = await db.addClassList('A');
    final crop = Uint8List.fromList([1, 2, 3]);
    final id = await db.addSheet(quizId: quiz, classListId: list, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}', nameCrop: crop);
    expect((await db.sheetsFor(quiz)).single.nameCrop, isNull);
    expect((await db.sheetsOfClass(list)).single.nameCrop, isNull);
    final full = (await db.sheetsFor(quiz, withCrop: true)).single;
    expect(full.nameCrop, crop);
    expect((full.classListId, full.id), (list, id));
    expect(await db.nameCrop(id), crop);
    expect(await db.nameCrop(id + 1), isNull);
    final views = await sheetViews(db, (await db.getQuiz(quiz))!, withCrop: true);
    expect(views.single.row.nameCrop, crop);
  });
}
