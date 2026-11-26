import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/engine/capture.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// The quiz `outcome` reads, set by [seedClassQuiz]: the engine names the quiz a sheet is of.
var scanQuizId = 1;

/// A 20-question quiz, key all A, and a class list; returns (quiz id, class list id).
Future<(int, int)> seedClassQuiz(WidgetTester tester, AppDb db,
    {List<(String, String)> students = const [('004217', 'Ana Reyes'), ('004218', 'Ben Cruz')]}) async {
  final quiz = await seedQuiz(tester, db, 'Math Quiz 3', [{...abcd, 'count': 20}], key: {
    'questions': {for (var i = 1; i <= 20; i++) 'q$i': {'answer': 'A'}}
  });
  scanQuizId = quiz;
  final list = (await tester.runAsync(() async {
    final l = await db.addClassList('Grade 8 Rizal');
    for (final (id, name) in students) {
      await db.addStudent(classListId: l, studentId: id, name: name);
    }
    await db.setQuizClasses(quiz, [l]); // a sheet saved in a class its quiz doesn't use makes the scanner ask
    return l;
  }))!;
  return (quiz, list);
}

ScanOutcome outcome(String studentId, Map<String, Object?> responses,
        {List<Flag> flags = const [], List<int>? photo, int? quiz}) =>
    ScanOutcome(
        templateId: quiz ?? scanQuizId,
        responses: {'student_id': studentId, ...responses},
        flags: flags,
        photoWebp: photo == null ? null : Uint8List.fromList(photo));

/// Every kept photo, as the bytes of each in sheet order.
Future<List<List<int>>> savedPhotos(WidgetTester tester, AppDb db) async =>
    (await tester.runAsync(() async => [for (final p in await db.select(db.sheetPhotos).get()) p.webp]))!;

/// Records the signals instead of beeping.
class FakeFeedback implements ScanFeedback {
  final signals = <ScanSignal>[];
  var _mode = FeedbackMode.both;

  @override
  Future<FeedbackMode> mode() async => _mode;
  @override
  Future<void> setMode(FeedbackMode m) async => _mode = m;
  @override
  Future<void> signal(ScanSignal s) async => signals.add(s);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// [auto]: photos the camera captures by itself, in turn.
List<Override> scanOverrides(List<ScanOutcome Function()> script,
        {List<Uint8List> auto = const [], ScanFeedback? feedback}) => [
      scanFeedbackProvider.overrideWithValue(feedback ?? FakeFeedback()),
      engineProvider.overrideWithValue(StubEngine(script)),
      captureProvider.overrideWithValue(() async => FakeCaptureSource(Uint8List.fromList([1, 2, 3]), auto: auto)),
    ];

Future<List<Map<String, dynamic>>> savedResponses(WidgetTester tester, AppDb db, int quiz) async => [
      for (final s in (await tester.runAsync(() => db.sheetsFor(quiz)))!)
        jsonDecode(s.responsesJson) as Map<String, dynamic>
    ];
