import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _spec(String name, int count) => {
      'name': name,
      'paper': 'a4',
      'sections': [{'type': 'options', 'options': 4, 'count': count}],
    };

void main() {
  late AppDb db;
  setUp(() => db = AppDb.memory());
  tearDown(() => db.close());

  test('allTemplates holds every quiz by id', () async {
    final a = await createQuiz(db, _spec('A', 5)), b = await createQuiz(db, _spec('B', 8));
    final all = await allTemplates(db);
    expect(all.keys, unorderedEquals([a, b]));
    expect(all[a]!.id, a);
  });

  test('a new quiz is there on the next call', () async {
    final a = await createQuiz(db, _spec('A', 5));
    expect((await allTemplates(db)).keys, [a]);
    final b = await createQuiz(db, _spec('B', 5));
    expect((await allTemplates(db)).keys, unorderedEquals([a, b]));
  });

  test('an edited quiz is read with its new layout, not a cached one', () async {
    final id = await createQuiz(db, _spec('A', 5));
    expect((await allTemplates(db))[id]!.questions.where((q) => q.id.startsWith('q')), hasLength(5));
    await updateQuizSpec(db, id, _spec('A', 12));
    expect((await allTemplates(db))[id]!.questions.where((q) => q.id.startsWith('q')), hasLength(12));
  });

  test('a renamed quiz shows its new name', () async {
    final id = await createQuiz(db, _spec('A', 5));
    expect((await allTemplates(db))[id]!.name, 'A');
    await updateQuizSpec(db, id, _spec('Renamed', 5));
    expect((await allTemplates(db))[id]!.name, 'Renamed');
  });

  test('a deleted quiz is gone from the next call', () async {
    final a = await createQuiz(db, _spec('A', 5)), b = await createQuiz(db, _spec('B', 5));
    await allTemplates(db);
    await db.deleteQuiz(a);
    expect((await allTemplates(db)).keys, [b]);
  });

  test('a quiz row whose template cannot be read is skipped, the others stay', () async {
    final a = await createQuiz(db, _spec('A', 5)), b = await createQuiz(db, _spec('B', 5));
    await db.customStatement("UPDATE quizzes SET template_json = '{\"format\": 99}' WHERE id = ?", [a]);
    expect((await allTemplates(db)).keys, [b]);
  });

  test('a quiz row whose template is not even JSON is skipped too', () async {
    final a = await createQuiz(db, _spec('A', 5)), b = await createQuiz(db, _spec('B', 5));
    await db.customStatement("UPDATE quizzes SET template_json = 'garbage' WHERE id = ?", [a]);
    expect((await allTemplates(db)).keys, [b]);
  });
}
