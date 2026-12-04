/// Writes BubbleLibre's sample data as an ordinary backup file, with the app's own code, so nothing
/// sample-related ships in the app. Restore it from Settings > Restore. Cases: docs/superpowers/specs/2026-11-04-app-design-v2/SAMPLE-DATA.md
///
/// Run from app/:  flutter test tool/seed_sample.dart
/// Output: $BL_SAMPLE_OUT, else ~/Downloads/bubblelibre-sample.xlsx. Dates follow the run date; the data is fixed (seed 2026).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

const _first = [
  'Maria', 'Jose', 'Rafael', 'Liza', 'Paolo', 'Katrina', 'Miguel', 'Angela', 'Joaquin', 'Bianca', 'Dennis', 'Trisha',
  'Ramon', 'Cecilia', 'Noel', 'Patricia', 'Efren', 'Marites', 'Carlo', 'Joy', 'Arnel', 'Rhea', 'Lorenzo', 'Gemma',
  'Victor', 'Aileen', 'Renato', 'Camille', 'Edgar', 'Nina', 'Felix', 'Hazel', 'Manuel', 'Irene', 'Oscar', 'Lyn',
];
const _last = [
  'Dela Cruz', 'Garcia', 'Mendoza', 'Villanueva', 'Aquino', 'Bautista', 'Castillo', 'Domingo', 'Flores', 'Gonzales',
  'Hernandez', 'Ignacio', 'Javier', 'Lacson', 'Magsaysay', 'Navarro', 'Ocampo', 'Pascual', 'Quizon', 'Ramos',
  'Salazar', 'Tolentino', 'Ubaldo', 'Valdez', 'Yap', 'Zamora', 'Nuñez', 'Muñoz', 'Piñol', 'Ibañez',
];

const _abcd = 'ABCD';
Map<String, dynamic> _options(int n, [int choices = 4]) => {'type': 'options', 'options': choices, 'count': n};

/// Class name, colour (null: the app picks one), student count.
const _classes = [
  ('Grade 8 Malunggay', '#3E8E5E', 40),
  ('Grade 8 Kamagong', '#3A7BD5', 38),
  ('Grade 8 Narra', '#D0663B', 36),
  ('Grade 8 Acacia', '#C99A1E', 35),
  ('Grade 8 Sampaguita', '#B5446E', 34), // a custom colour
  ('Grade 9 Ipil', '#1F8F8F', 36), // twelve-digit IDs
  ('Grade 9 Yakal', '#5B6B14', 35), // a custom colour
  ('Grade 9 Mahogany', null, 33),
  ('Grade 10 Doña Nuñez', null, 30), // ñ, and very long names
  ('Grade 7 Rizal', null, 31),
  ('Test sheets', null, 5),
];

/// A PNG of one row of bubbles as the check screen shows it: filled ones dark, an erased one light.
Uint8List _cropPng({required int columns, required String reason, required List<(int, int)> cells, required int dark}) {
  final (w, h) = (columns * 44 + 16, 60);
  final px = Uint8List(w * h)..fillRange(0, w * h, 255);
  for (var c = 0; c < columns; c++) {
    final (cx, cy) = (30.0 + c * 44, 30.0);
    final marked = cells.any((e) => e.$2 == c);
    final shade = !marked ? 255 : (reason == 'erased' && c != dark ? 205 : 40);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final d = sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
        if (d >= 12 && d <= 15) {
          px[y * w + x] = 60;
        } else if (d < 12 && marked) {
          px[y * w + x] = shade;
        }
      }
    }
  }
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0); // filter: none
    raw.add(px.sublist(y * w, (y + 1) * w));
  }
  Uint8List chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    final b = ByteData(4)..setUint32(0, data.length);
    final crc = ByteData(4)..setUint32(0, getCrc32(body));
    return Uint8List.fromList([...b.buffer.asUint8List(), ...body, ...crc.buffer.asUint8List()]);
  }

  final head = ByteData(13)
    ..setUint32(0, w)
    ..setUint32(4, h)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 0); // grayscale
  return Uint8List.fromList([
    137, 80, 78, 71, 13, 10, 26, 10,
    ...chunk('IHDR', head.buffer.asUint8List()),
    ...chunk('IDAT', zlib.encode(raw.toBytes())),
    ...chunk('IEND', const []),
  ]);
}

class _Q {
  _Q(this.id, this.choices, this.answer);
  final String id;
  final List<String> choices;
  final String answer;
}

class _Quiz {
  _Quiz(this.id, this.qs);
  final int id;
  final List<_Q> qs;
}

Future<void> seedSample(AppDb db, {required DateTime today}) async {
  final rng = Random(2026);
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);

  // --- classes and students
  final names = <String>{'Reyes, Ana', 'Cruz, Ben', 'Santos, Carla', 'Bautista, Jonah'};
  String name(bool long) {
    String pick(List<String> l) => l[rng.nextInt(l.length)];
    while (true) {
      final n = long
          ? 'de los Santos-${pick(_last)} ${pick(_last)}, ${pick(_first)} ${pick(_first)} ${pick(_first)}'
          : '${pick(_last)}, ${pick(_first)}';
      if (names.add(n)) return n;
    }
  }

  final classIds = <int>[];
  final roster = <List<Student>>[];
  for (final (k, (cname, color, count)) in _classes.indexed) {
    final cid = await db.addClassList(cname, color: color);
    classIds.add(cid);
    // one roster per class, as an import adds it: a class's first roster was there for every quiz (Missed counts as 0)
    final list = <({String studentId, String name})>[];
    for (var i = 0; i < count; i++) {
      var n = name(k == 8);
      if (k == 0) n = const {17: 'Reyes, Ana', 18: 'Cruz, Ben', 19: 'Santos, Carla'}[i] ?? n;
      final id = k == 5 ? '13601234${(5000 + i).toString().padLeft(4, '0')}' : (4200 + k * 100 + i).toString().padLeft(6, '0');
      list.add((studentId: id, name: n));
    }
    await db.addStudents(cid, list);
    roster.add(await db.studentsIn(cid));
  }

  // --- quizzes
  Future<_Quiz> makeQuiz(String qname, List<Map<String, dynamic>> sections, int offset,
      {String paper = 'a4', int digits = 6, bool key = true, int pass = 70, List<int> classes = const [], bool printed = true, bool dated = true}) async {
    final spec = {'name': qname, 'paper': paper, 'student_id_digits': digits, 'sections': sections};
    final id = await createQuiz(db, spec, quizDate: dated ? day(offset) : null);
    final qs = <_Q>[];
    for (final s in sections) {
      final choices = s['type'] == 'true_false' ? ['T', 'F'] : [for (var c = 0; c < (s['options'] as int); c++) String.fromCharCode(65 + c)];
      for (var i = 0; i < (s['count'] as int); i++) {
        final n = qs.length + 1;
        qs.add(_Q('q$n', choices, s['type'] == 'true_false' ? choices[rng.nextInt(2)] : choices[(n - 1) % choices.length]));
      }
    }
    if (key) await db.setKey(id, jsonEncode({'template_id': id, 'questions': {for (final q in qs) q.id: {'answer': q.answer}}}));
    await db.setPassPercent(id, pass);
    await db.setQuizClasses(id, [for (final c in classes) classIds[c]]);
    await (db.update(db.quizzes)..where((q) => q.id.equals(id))).write(QuizzesCompanion(
        createdAt: Value(dated ? day(offset) : today), printedAt: Value(printed ? day(offset - 1) : null)));
    return _Quiz(id, qs);
  }

  /// A student's answers: [exact] of them right, from the start; else each right with chance [p].
  Map<String, Object?> answers(_Quiz q, String studentId, {double p = 0.75, int? exact}) => {
        'student_id': studentId,
        for (final (i, x) in q.qs.indexed)
          x.id: (exact != null ? i < exact : rng.nextDouble() < p)
              ? x.answer
              : (x.choices.where((c) => c != x.answer).toList()..shuffle(rng)).first,
      };

  Future<int> sheet(_Quiz q, int k, Student? s, Map<String, Object?> responses,
      {List<Map<String, dynamic>> flags = const [], Uint8List? photo}) =>
      db.addSheet(
          quizId: q.id,
          classListId: classIds[k],
          studentRowId: s?.id,
          responsesJson: jsonEncode(responses),
          flagsJson: jsonEncode(flags),
          resolvedJson: '{}',
          photo: photo);

  /// Every student of class [k] except [skip] (by ID), with answers at chance [p].
  Future<void> scanClass(_Quiz q, int k, double p, {Set<String> skip = const {}, Map<String, int> exact = const {}}) async {
    for (final s in roster[k]) {
      if (!skip.contains(s.studentId)) await sheet(q, k, s, answers(q, s.studentId, p: p, exact: exact[s.name]));
    }
  }

  // the sample's sheets are dated in the past: its students were on the lists then
  await db.update(db.students).write(const StudentsCompanion(addedAt: Value(null)));

  Future<void> dateSheets(_Quiz q, int offset) => (db.update(db.sheets)..where((s) => s.quizId.equals(q.id)))
      .write(SheetsCompanion(createdAt: Value(DateTime(today.year, today.month, today.day + offset, 10))));

  Map<String, dynamic> flag(String q, String reason, List<(int, int)> cells, Object? suggestion, [int cols = 4]) => {
        'question': q,
        'reason': reason,
        'cells': [for (final (r, c) in cells) [r, c]],
        'suggestion': suggestion,
        'crop_png': base64Encode(_cropPng(
            columns: cols, reason: reason, cells: cells, dark: suggestion is String ? _abcd.indexOf(suggestion) : -1)),
      };

  // Marked a while ago, oldest first, so Math Quiz 3 is the last scan on the phone.
  final reading = [
    for (final (i, pass) in [60, 70, 75].indexed)
      await makeQuiz('Reading Quiz ${i + 1}', [_options(20)], -30 + 7 * i, pass: pass, classes: [0]),
  ];
  for (final (i, q) in reading.indexed) {
    await scanClass(q, 0, 0.7, skip: {'004205', '004231'}, exact: {'Reyes, Ana': 14}); // Ana: 70% on each, with three pass marks
    await dateSheets(q, -30 + 7 * i);
  }

  final periodic = await makeQuiz('Periodic Test 1', [_options(40)], -17, classes: [0, 1, 2]);
  await scanClass(periodic, 0, 0.78, skip: {'004233'});
  await scanClass(periodic, 1, 0.74);
  await scanClass(periodic, 2, 0.8);
  await dateSheets(periodic, -17);

  final science1 = await makeQuiz('Science Quiz 1', [{'type': 'true_false', 'count': 10}, _options(10)], -13, classes: [4]);
  await scanClass(science1, 4, 0.8, skip: {roster[4][3].studentId});
  await dateSheets(science1, -13);

  final araling = await makeQuiz('Araling Panlipunan Quiz 2', [_options(25)], -9, classes: [6]);
  await scanClass(araling, 6, 0.52, skip: {roster[6][5].studentId});
  await dateSheets(araling, -9);

  final english = await makeQuiz('English Quiz 1', [_options(30)], -6, classes: [1]);
  await scanClass(english, 1, 0.84, skip: {roster[1][11].studentId}); // one student absent
  await dateSheets(english, -6);

  final survey = await makeQuiz('Reading Survey 66', [_options(66, 5)], -4, classes: [3]);
  await scanClass(survey, 3, 0.7);
  await db.removeStudent(roster[3][7].id); // off the list, scores kept
  await dateSheets(survey, -4);

  final lrn = await makeQuiz('LRN Quiz', [_options(10)], -2, digits: 12, classes: [5]);
  await scanClass(lrn, 5, 0.8);
  await dateSheets(lrn, -2);

  // Scanned while another quiz, or another class, was selected: the app routed them here and says so.
  Future<void> moved(_Quiz q, int k, int i, String from) => db.addSheet(
      quizId: q.id,
      classListId: classIds[k],
      studentRowId: roster[k][i].id,
      responsesJson: jsonEncode(answers(q, roster[k][i].studentId, p: 0.7)),
      flagsJson: '[]',
      resolvedJson: '{}',
      movedFrom: from);
  await moved(science1, 4, 3, 'quiz');
  await moved(araling, 6, 5, 'class');
  await dateSheets(science1, -13);
  await dateSheets(araling, -9);

  // An ID that is on no class list, and a quiz that was scanned before its answer key was set.
  await sheet(survey, 3, null, answers(survey, '007777'));
  await dateSheets(survey, -4);
  final filipino = await makeQuiz('Filipino Quiz 3', [_options(15)], -8, key: false, classes: [7]);
  await scanClass(filipino, 7, 0.7);
  await dateSheets(filipino, -8);

  // A late enrollee: added after the scan, whose sheet's ID the app could not read.
  await db.addStudent(classListId: classIds[2], studentId: '004999', name: 'Bautista, Jonah');
  final lateSheet = {...answers(periodic, '', p: 0.7), 'student_id': null};
  await sheet(periodic, 2, null, lateSheet, flags: [
    {'question': 'student_id', 'reason': 'ambiguous', 'cells': [[4, 5], [9, 5]], 'suggestion': '004999'}
  ]);
  await dateSheets(periodic, -17);

  // Coming up and a draft.
  await makeQuiz('Science Quiz 2', [_options(50)], 3, key: false, classes: [2, 3]);
  await makeQuiz('Filipino Quiz 4', [_options(25)], 0, key: false, printed: false, dated: false);

  // In progress: Math Quiz 3, the letter-size sheet the three photos show.
  final math = await makeQuiz('Math Quiz 3', [_options(20)], 0, paper: 'letter', classes: [0, 1]);
  final photos = {for (final n in ['ana', 'ben', 'carla']) n: File('tool/sample/flow-$n.webp').readAsBytesSync()};
  Map<String, Object?> pattern(String id, {Map<String, Object?> change = const {}}) =>
      {'student_id': id, for (final q in math.qs) q.id: q.answer, ...change};
  final missing = {for (final i in [2, 5, 9, 13, 19, 23, 30, 36]) (4200 + i).toString().padLeft(6, '0')};
  final doubleMark = (4200 + 4).toString().padLeft(6, '0');
  for (final s in roster[0]) {
    if (missing.contains(s.studentId)) continue;
    if (s.name == 'Reyes, Ana') {
      await sheet(math, 0, s, pattern('004217'), photo: photos['ana']);
    } else if (s.name == 'Cruz, Ben') {
      // q1 wrong, q7 unclear: the A was erased next to C, the right answer
      await sheet(math, 0, s, pattern('004218', change: {'q1': 'B', 'q7': null}),
          flags: [flag('q7', 'erased', [(0, 2), (0, 0)], 'C')], photo: photos['ben']);
    } else if (s.studentId == doubleMark) {
      await sheet(math, 0, s, answers(math, s.studentId, p: 0.8)..['q12'] = null,
          flags: [flag('q12', 'multiple', [(0, 1), (0, 3)], null)]);
    } else {
      await sheet(math, 0, s, answers(math, s.studentId, p: 0.78));
    }
  }
  // Carla wrote her ID wrong (004291): her sheet is not on the list.
  await sheet(math, 0, null, pattern('004291', change: {for (final i in [1, 2, 3, 4, 5]) 'q$i': 'AABBA'[i - 1]}), photo: photos['carla']);
  await dateSheets(math, 0);

  await db.setPref('paper', 'a4');
}

/// Writes the sample backup to [path].
Future<void> writeSample(String path, {required DateTime today}) async {
  final db = AppDb.memory()..random = Random(2026); // the same ids every run
  try {
    await seedSample(db, today: today);
    await writeBackupXlsx(db, path, school: 'Bagong Pag-asa Integrated School', teacher: 'Ms. Lourdes Aquino');
  } finally {
    await db.close();
  }
}

void main() {
  test('write the sample backup', () async {
    final out = Platform.environment['BL_SAMPLE_OUT'] ?? '${Platform.environment['HOME']}/Downloads/bubblelibre-sample.xlsx';
    final now = DateTime.now();
    await writeSample(out, today: DateTime(now.year, now.month, now.day));
    // ignore: avoid_print
    // A class list to import, with IDs of mixed length (Excel drops leading zeros): Import shows its warning.
    final mixed = '${File(out).parent.path}/bubblelibre-mixed-ids.csv';
    File(mixed).writeAsStringSync('\u{FEFF}ID,Name\n4217,Ana Reyes\n004218,Ben Cruz\n4219,Carla Santos\n12345678,Dino Lopez\n');
    // ignore: avoid_print
    print('Wrote $mixed');
    // ignore: avoid_print
    print('Wrote $out (${(File(out).lengthSync() / 1024).round()} KB)');
  });
}
