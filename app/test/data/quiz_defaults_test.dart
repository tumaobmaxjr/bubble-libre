import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_defaults.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDb db;
  setUp(() {
    db = AppDb.memory();
    addTearDown(db.close);
  });

  test('nothing stored yet: null', () async {
    expect(await loadQuizDefaults(db), isNull);
  });

  test('every field comes back as saved', () async {
    final a = await db.addClassList('7-A'), b = await db.addClassList('7-B');
    await saveQuizDefaults(db, (classIds: [a, b], passPercent: 80, keyMethod: 'scan', digits: 8, perPage: 2, points: 1.5, paper: 'letter'));
    final d = (await loadQuizDefaults(db))!;
    expect([d.classIds, d.passPercent, d.keyMethod, d.digits, d.perPage, d.points, d.paper], [[a, b], 80, 'scan', 8, 2, 1.5, 'letter']);
  });

  test('a class deleted since is dropped', () async {
    final a = await db.addClassList('7-A'), b = await db.addClassList('7-B');
    await saveQuizDefaults(db, (classIds: [a, b], passPercent: 70, keyMethod: 'typeIn', digits: 6, perPage: 1, points: null, paper: 'a4'));
    await db.deleteClassList(b);
    expect((await loadQuizDefaults(db))!.classIds, [a]);
  });

  test('settings stored before paper was remembered still load, with no paper', () async {
    await db.setPref('last_quiz_settings', '{"classIds":[],"passPercent":80,"keyMethod":"scan","digits":7,"perPage":1,"points":null}');
    final d = (await loadQuizDefaults(db))!;
    expect((d.passPercent, d.paper), (80, null));
  });

  test('a damaged value is ignored, never thrown', () async {
    await db.setPref('last_quiz_settings', '{not json');
    expect(await loadQuizDefaults(db), isNull);
    await db.setPref('last_quiz_settings', '{"passPercent": "x"}');
    expect(await loadQuizDefaults(db), isNull);
  });
}
