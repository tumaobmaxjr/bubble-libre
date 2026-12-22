import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:drift/native.dart';

import '../sheet/template.dart' show Template, markerBlock;
import 'backup_reminder.dart' show BackupState, PlaceState;

part 'db.g.dart';

const maxTemplateId = 62499; // 250 * 250 - 1, see ADR-0001

/// The order quizzes were made in: ids are random, so it is createdAt, then name and id for the same second.
int compareMade(Quiz a, Quiz b) {
  final byTime = (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
  if (byTime != 0) return byTime;
  final byName = compareNames(a.name, b.name);
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

@DataClassName('Quiz')
class Quizzes extends Table {
  IntColumn get id => integer()(); // the template id
  TextColumn get name => text()();
  TextColumn get templateJson => text()();
  TextColumn get keyJson => text().nullable()();
  DateTimeColumn get printedAt => dateTime().nullable()();
  DateTimeColumn get quizDate => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  IntColumn get passPercent => integer().withDefault(const Constant(70))();
  IntColumn get retakeOf => integer().nullable()(); // the original quiz, when this one is a retake quiz
  TextColumn get retakeRule => text().nullable()(); // 'highest' | 'latest': which try counts; kept on the original quiz
  DateTimeColumn get changedAt => dateTime().nullable()(); // kept by triggers, see [AppDb.triggers]; null = never since v9
  DateTimeColumn get keySheetAt => dateTime().nullable()(); // a key sheet was printed: locks the layout, but the quiz is still not printed
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ClassList')
class ClassLists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get color => text().nullable()(); // #RRGGBB; null shows a stable pick, see classColor
  DateTimeColumn get changedAt => dateTime().nullable()(); // kept by triggers, see [AppDb.triggers]; null = no student or sheet yet
}

@DataClassName('Student')
class Students extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get classListId => integer().references(ClassLists, #id)();
  TextColumn get studentId => text()(); // text: "004217" stays "004217"
  TextColumn get name => text()();
  DateTimeColumn get removedAt => dateTime().nullable()(); // off the class list, sheets and scores kept
  DateTimeColumn get addedAt => dateTime().nullable()(); // when they first joined the list; null (before v8, or the first roster) = was there
  // the last time away: removed at leftAt, added again at backAt
  DateTimeColumn get leftAt => dateTime().nullable()();
  DateTimeColumn get backAt => dateTime().nullable()();
  @override
  List<Set<Column>> get uniqueKeys => [
        {classListId, studentId},
      ];
}

/// The name crop and flag crops, for the check screens. The sheet's photo is in [SheetPhotos].
@DataClassName('SheetRow')
class Sheets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get quizId => integer().references(Quizzes, #id)();
  IntColumn get classListId => integer().references(ClassLists, #id)();
  IntColumn get studentRowId => integer().nullable().references(Students, #id)();
  TextColumn get responsesJson => text()();
  TextColumn get flagsJson => text()();
  TextColumn get resolvedJson => text()();
  TextColumn get movedFrom => text().nullable()(); // 'quiz' or 'class': scanned in another quiz or class than the one selected
  BlobColumn get nameCrop => blob().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  // typed by the teacher, no photo: answers in responsesJson, or only a total in typedScore
  BoolColumn get typed => boolean().withDefault(const Constant(false))();
  RealColumn get typedScore => real().nullable()();
  TextColumn get typedReason => text().nullable()(); // 'lost' | 'oral' | 'other'
  TextColumn get setLetter => text().nullable()(); // 'B' | 'C' | 'D'; null = Set A, or a quiz with one set
}

/// One sheet's evidence photo (grayscale WebP), deleted with the sheet by the database itself so no
/// path can leave an orphan. Apart from [Sheets] because screens reload every sheet row on each write
/// (see [AppDb.live]), and that must not read a class's worth of photos each time.
class SheetPhotos extends Table {
  IntColumn get sheetId => integer().references(Sheets, #id, onDelete: KeyAction.cascade)();
  BlobColumn get webp => blob()();
  @override
  Set<Column> get primaryKey => {sheetId};
}

/// The classes taking a quiz, scanned yet or not.
class QuizClasses extends Table {
  IntColumn get quizId => integer().references(Quizzes, #id, onDelete: KeyAction.cascade)();
  IntColumn get classListId => integer().references(ClassLists, #id, onDelete: KeyAction.cascade)();
  @override
  Set<Column> get primaryKey => {quizId, classListId};
}

/// A student excused or exempt from a quiz; ignored while the student has a sheet on it. Deleted with the quiz or the student.
class StudentMarks extends Table {
  IntColumn get quizId => integer().references(Quizzes, #id, onDelete: KeyAction.cascade)();
  IntColumn get studentRowId => integer().references(Students, #id, onDelete: KeyAction.cascade)();
  TextColumn get mark => text()(); // 'excused' | 'exempt'
  @override
  Set<Column> get primaryKey => {quizId, studentRowId};
}

class Prefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

/// Set B, C or D of a quiz: its layout under another sheet number, with its own key. Set A is the quiz's own row
/// (spec 2026-12-18). A quiz with one set has no rows here.
@DataClassName('QuizSet')
class QuizSets extends Table {
  IntColumn get id => integer()(); // the template id on its corner squares
  IntColumn get quizId => integer().references(Quizzes, #id, onDelete: KeyAction.cascade)();
  TextColumn get letter => text()(); // 'B' | 'C' | 'D'
  TextColumn get keyJson => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<Set<Column>> get uniqueKeys => [
        {quizId, letter}
      ];
}

/// A colour a class can be saved with: #RRGGBB.
bool isClassColor(String s) => RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(s);

void _checkColor(String? color) {
  if (color != null && !isClassColor(color)) throw ArgumentError.value(color, 'color', 'must be #RRGGBB');
}

/// Compares IDs when a spreadsheet may have dropped the leading zeros: 004217 and 4217 are the same student.
/// [updateStudent] found [name] with that ID already; [removed] says they were taken off the class.
class StudentIdTaken implements Exception {
  const StudentIdTaken(this.name, this.removed);
  final String name;
  final bool removed;
  @override
  String toString() => 'StudentIdTaken($name, removed: $removed)';
}

String studentIdKey(String id) => id.replaceFirst(RegExp(r'^0+'), '');

/// The student with [id]: the exact ID, else the only one equal ignoring leading zeros. Two such are never guessed between.
Student? studentWithId(List<Student> students, String id) {
  final exact = students.where((s) => s.studentId == id).firstOrNull;
  if (exact != null) return exact;
  final alike = students.where((s) => studentIdKey(s.studentId) == studentIdKey(id)).toList();
  return alike.length == 1 ? alike.single : null;
}

const _accents = {'àáâãäå': 'a', 'ç': 'c', 'èéêë': 'e', 'ìíîï': 'i', 'ñ': 'n', 'òóôõö': 'o', 'ùúûü': 'u', 'ýÿ': 'y'};
final _plain = {for (final e in _accents.entries) for (final c in e.key.split('')) c: e.value};
final _accented = RegExp('[${_accents.keys.join()}]');
final _combiningMarks = RegExp('[\u0300-\u036f]'); // a file may spell ñ as n + a combining tilde

/// A name for searching and sorting: lower case, without accents, so "nunez" finds "Nuñez".
String foldName(String name) =>
    name.toLowerCase().replaceAll(_combiningMarks, '').replaceAllMapped(_accented, (m) => _plain[m[0]]!);

final _runs = RegExp(r'\d+|\D+');
final _digits = RegExp(r'^\d');
final _leadingZeros = RegExp(r'^0+');

/// [foldName] order with numbers read by value, so "Grade 7" comes before "Grade 10".
int compareNames(String a, String b) {
  final x = foldName(a), y = foldName(b);
  final i = _runs.allMatches(x).iterator, j = _runs.allMatches(y).iterator;
  while (true) {
    final more = i.moveNext(), other = j.moveNext();
    if (!more || !other) return more ? 1 : (other ? -1 : x.compareTo(y)); // "07" and "7": the spelling decides
    var p = i.current[0]!, q = j.current[0]!;
    if (_digits.hasMatch(p) && _digits.hasMatch(q)) {
      p = p.replaceFirst(_leadingZeros, '');
      q = q.replaceFirst(_leadingZeros, '');
      if (p.length != q.length) return p.length - q.length; // no int.parse: a long ID would overflow
    }
    final c = p.compareTo(q);
    if (c != 0) return c;
  }
}

const _particles = {'de', 'del', 'dela', 'la', 'delos', 'los', 'san', 'sta', 'sta.', 'santa', 'santo'};

/// How a student is shown: "Reyes, Ana". A name with a comma stays as stored; else the last word moves first,
/// with particles kept in the surname ("Juan Dela Cruz" -> "Dela Cruz, Juan"). One word stays.
String lastFirst(String name) {
  final n = name.trim();
  if (n.contains(',')) return n;
  final w = n.split(RegExp(r'\s+'));
  if (w.length < 2) return n;
  var i = w.length - 1; // where the surname starts
  while (i > 1 && _particles.contains(w[i - 1].toLowerCase())) {
    i--;
  }
  return '${w.sublist(i).join(' ')}, ${w.sublist(0, i).join(' ')}';
}

/// What a list sorts on for "Last name": the surname [lastFirst] shows, folded.
String lastNameKey(String name) => foldName(lastFirst(name)).split(',').first.trim();

/// The Student ID read on the sheet; null when it was flagged or left blank.
String? clearlyReadId(SheetRow sheet) {
  final id = jsonDecode(sheet.responsesJson)['student_id'];
  final flagged = (jsonDecode(sheet.flagsJson) as List).any((f) => f['question'] == 'student_id');
  return flagged || id is! String || id.isEmpty ? null : id;
}

@DriftDatabase(tables: [Quizzes, ClassLists, Students, Sheets, SheetPhotos, QuizClasses, StudentMarks, Prefs, QuizSets])
class AppDb extends _$AppDb {
  AppDb(super.e);
  AppDb.open(File file) : super(NativeDatabase(file));
  AppDb.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 11;

  /// Keep `changed_at` on classes and quizzes (what "Changed" sorts by). In SQL, not in the write methods: about 20
  /// of them write these tables, and the next one added cannot forget. `now` is drift's own storage for a DateTime.
  /// An AFTER UPDATE on the table itself runs only when `changed_at` was not itself written, so the stamp cannot loop
  /// (SQLite's `recursive_triggers` is off as well). A scan counts as a change to its class and its quiz.
  static const _now = "CAST(strftime('%s','now') AS INTEGER)";
  /// On the table v11 adds: an older file gets them with it.
  static const _setTriggers = [
    'CREATE TRIGGER IF NOT EXISTS quiz_set_added AFTER INSERT ON quiz_sets BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = NEW.quiz_id; END',
    'CREATE TRIGGER IF NOT EXISTS quiz_set_changed AFTER UPDATE ON quiz_sets BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = NEW.quiz_id; END',
    'CREATE TRIGGER IF NOT EXISTS quiz_set_removed AFTER DELETE ON quiz_sets BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = OLD.quiz_id; END',
  ];
  @visibleForTesting
  static const triggers = [
    ..._setTriggers,
    'CREATE TRIGGER IF NOT EXISTS class_added AFTER INSERT ON class_lists BEGIN '
        'UPDATE class_lists SET changed_at = $_now WHERE id = NEW.id; END',
    'CREATE TRIGGER IF NOT EXISTS class_changed AFTER UPDATE ON class_lists WHEN NEW.changed_at IS OLD.changed_at BEGIN '
        'UPDATE class_lists SET changed_at = $_now WHERE id = NEW.id; END',
    'CREATE TRIGGER IF NOT EXISTS student_added AFTER INSERT ON students BEGIN '
        'UPDATE class_lists SET changed_at = $_now WHERE id = NEW.class_list_id; END',
    'CREATE TRIGGER IF NOT EXISTS student_changed AFTER UPDATE ON students BEGIN '
        'UPDATE class_lists SET changed_at = $_now WHERE id IN (NEW.class_list_id, OLD.class_list_id); END',
    'CREATE TRIGGER IF NOT EXISTS quiz_added AFTER INSERT ON quizzes BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = NEW.id; END',
    'CREATE TRIGGER IF NOT EXISTS quiz_changed AFTER UPDATE ON quizzes WHEN NEW.changed_at IS OLD.changed_at BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = NEW.id; END',
    'CREATE TRIGGER IF NOT EXISTS sheet_added AFTER INSERT ON sheets BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = NEW.quiz_id; '
        'UPDATE class_lists SET changed_at = $_now WHERE id = NEW.class_list_id; END',
    'CREATE TRIGGER IF NOT EXISTS sheet_changed AFTER UPDATE ON sheets BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id IN (NEW.quiz_id, OLD.quiz_id); '
        'UPDATE class_lists SET changed_at = $_now WHERE id IN (NEW.class_list_id, OLD.class_list_id); END',
    'CREATE TRIGGER IF NOT EXISTS sheet_removed AFTER DELETE ON sheets BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = OLD.quiz_id; '
        'UPDATE class_lists SET changed_at = $_now WHERE id = OLD.class_list_id; END',
    'CREATE TRIGGER IF NOT EXISTS quiz_class_added AFTER INSERT ON quiz_classes BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = NEW.quiz_id; END',
    'CREATE TRIGGER IF NOT EXISTS quiz_class_removed AFTER DELETE ON quiz_classes BEGIN '
        'UPDATE quizzes SET changed_at = $_now WHERE id = OLD.quiz_id; END',
  ];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          for (final t in triggers) {
            await customStatement(t);
          }
        },
        // Drift runs this outside a transaction: a kill or full disk midway would leave "duplicate column"
        // on every later launch. The version goes inside too: drift's own stamp comes after the commit.
        onUpgrade: (m, from, to) => transaction(() async {
              if (from < 2) {
                await m.addColumn(quizzes, quizzes.quizDate);
                await m.addColumn(quizzes, quizzes.createdAt);
                await m.createTable(prefs);
                // date old quizzes by when they were printed, else their first scan, so Home can sort them
                await customStatement('UPDATE quizzes SET created_at = COALESCE(printed_at, '
                    '(SELECT MIN(created_at) FROM sheets WHERE sheets.quiz_id = quizzes.id))');
              }
              if (from < 3) await m.createTable(sheetPhotos);
              if (from < 4) {
                await m.addColumn(quizzes, quizzes.passPercent);
                // 75 was the one pass mark before v4: old quizzes keep the grades they had
                await customStatement('UPDATE quizzes SET pass_percent = 75');
                await m.createTable(quizClasses);
                await customStatement(
                    'INSERT INTO quiz_classes (quiz_id, class_list_id) SELECT DISTINCT quiz_id, class_list_id FROM sheets');
              }
              if (from < 5) await m.addColumn(classLists, classLists.color);
              if (from < 6) {
                await m.addColumn(students, students.removedAt);
                await m.addColumn(sheets, sheets.movedFrom);
              }
              if (from < 7) {
                await m.addColumn(quizzes, quizzes.retakeOf);
                await m.addColumn(quizzes, quizzes.retakeRule);
                await m.createTable(studentMarks);
              }
              if (from < 8) {
                await m.addColumn(students, students.addedAt);
                await m.addColumn(students, students.leftAt);
                await m.addColumn(students, students.backAt);
              }
              if (from < 9) {
                await m.addColumn(quizzes, quizzes.changedAt);
                await m.addColumn(classLists, classLists.changedAt);
                // Backfill with NULL-skipping aggregates. A UPDATE that leaves NULL as NULL would run its own
                // class_changed / quiz_changed trigger (NEW IS OLD) and stamp "now", so the triggers come after.
                await customStatement('UPDATE quizzes SET changed_at = (SELECT MAX(t) FROM '
                    '(SELECT quizzes.created_at AS t UNION ALL SELECT created_at FROM sheets WHERE sheets.quiz_id = quizzes.id))');
                await customStatement('UPDATE class_lists SET changed_at = (SELECT MAX(t) FROM ('
                    'SELECT added_at AS t FROM students WHERE class_list_id = class_lists.id '
                    'UNION ALL SELECT removed_at FROM students WHERE class_list_id = class_lists.id '
                    'UNION ALL SELECT left_at FROM students WHERE class_list_id = class_lists.id '
                    'UNION ALL SELECT back_at FROM students WHERE class_list_id = class_lists.id '
                    'UNION ALL SELECT created_at FROM sheets WHERE class_list_id = class_lists.id))');
                for (final t in triggers.where((t) => !_setTriggers.contains(t))) {
                  await customStatement(t);
                }
              }
              if (from < 10) {
                await m.addColumn(sheets, sheets.typed);
                await m.addColumn(sheets, sheets.typedScore);
                await m.addColumn(sheets, sheets.typedReason);
              }
              if (from < 11) {
                await m.createTable(quizSets);
                await m.addColumn(sheets, sheets.setLetter);
                await m.addColumn(quizzes, quizzes.keySheetAt);
                for (final t in _setTriggers) {
                  await customStatement(t);
                }
              }
              await customStatement('PRAGMA user_version = $to');
            }),
        beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
      );

  /// Writes a whole copy of the database, photos included, to the new file [path].
  Future<void> backupTo(String path) => customStatement('VACUUM INTO ?', [path]);

  /// How many quizzes and sheets the backup at [path] holds; null if it is not an intact BubbleLibre
  /// database this version of the app can open. Throws if [path] could not be examined, such as
  /// when this database is busy: that says nothing about the file.
  Future<({int quizzes, int sheets})?> backupContents(String path) async {
    await _detachBackup(); // one that failed to detach last time would block the ATTACH
    try {
      await customStatement('ATTACH DATABASE ? AS backup', [path]);
    } catch (e) {
      // By message: on the phone the error arrives wrapped, from the database's isolate.
      if ('$e'.contains('not a database') || '$e'.contains('malformed')) return null;
      rethrow;
    }
    Future<Object?> value(String sql) async => (await customSelect(sql).getSingle()).data.values.first;
    try {
      final version = await value('PRAGMA backup.user_version') as int;
      if (version < 1 || version > schemaVersion) return null;
      for (final table in [
        'quizzes', 'class_lists', 'students', 'sheets',
        if (version >= 2) 'prefs',
        if (version >= 3) 'sheet_photos',
        if (version >= 4) 'quiz_classes',
        if (version >= 7) 'student_marks',
        if (version >= 11) 'quiz_sets',
      ]) {
        await customSelect('SELECT * FROM backup.$table LIMIT 0').get();
      }
      if (version >= 5) await customSelect('SELECT color FROM backup.class_lists LIMIT 0').get();
      if (version >= 6) {
        await customSelect('SELECT removed_at FROM backup.students LIMIT 0').get();
        await customSelect('SELECT moved_from FROM backup.sheets LIMIT 0').get();
      }
      if (version >= 7) await customSelect('SELECT retake_of, retake_rule FROM backup.quizzes LIMIT 0').get();
      if (version >= 8) await customSelect('SELECT added_at, left_at, back_at FROM backup.students LIMIT 0').get();
      if (version >= 9) {
        await customSelect('SELECT changed_at FROM backup.quizzes LIMIT 0').get();
        await customSelect('SELECT changed_at FROM backup.class_lists LIMIT 0').get();
      }
      if (version >= 10) await customSelect('SELECT typed, typed_score, typed_reason FROM backup.sheets LIMIT 0').get();
      if (version >= 11) {
        await customSelect('SELECT id, quiz_id, letter, key_json FROM backup.quiz_sets LIMIT 0').get();
        await customSelect('SELECT set_letter FROM backup.sheets LIMIT 0').get();
        await customSelect('SELECT key_sheet_at FROM backup.quizzes LIMIT 0').get();
      }
      if (await value('PRAGMA backup.quick_check') != 'ok') return null;
      return (
        quizzes: await value('SELECT COUNT(*) FROM backup.quizzes') as int,
        sheets: await value('SELECT COUNT(*) FROM backup.sheets') as int,
      );
    } catch (e) {
      if ('$e'.contains('locked')) rethrow;
      return null; // sqlite could not read it: not a database, a damaged one, or a table missing
    } finally {
      await _detachBackup();
    }
  }

  Future<void> _detachBackup() async {
    try {
      await customStatement('DETACH DATABASE backup');
    } catch (_) {} // nothing attached, or sqlite refused: the answer does not depend on it
  }

  /// Picks the ids of new quizzes; tests pass a seeded one so a phone's numbers can be reproduced.
  Random random = Random();

  /// Ids of deleted quizzes (`used_template_ids`, a JSON list) and the frozen floor `highest_deleted_template_id`
  /// kept from before ids were random: no id up to the floor, or in the list, is ever handed out again,
  /// because a sheet printed with it may still be out there and the scanner only checks the marker id.
  Future<(int floor, Set<int> used)> usedTemplateIds() async => (
        int.tryParse(await getPref('highest_deleted_template_id') ?? '') ?? 0,
        {...(jsonDecode(await getPref('used_template_ids') ?? '[]') as List).cast<int>()},
      );

  /// Every id this phone has used: deleted ones and live quizzes, for [keepTemplateIds] on a restored database.
  Future<(int floor, Set<int> used)> templateIdMemory() async {
    final (floor, used) = await usedTemplateIds();
    return (floor, {...used, ...await _liveIds()});
  }

  /// The numbers on the sheets of every quiz and set on the phone.
  Future<Set<int>> _liveIds() async => {for (final q in await allQuizzes()) q.id, for (final s in await allSets()) s.id};

  /// Keeps [used] and ids up to [floor] from being handed out again; never forgets what is kept.
  Future<void> keepTemplateIds(int floor, Set<int> used) => transaction(() async {
        final (oldFloor, oldUsed) = await usedTemplateIds();
        if (floor > oldFloor) await setPref('highest_deleted_template_id', '$floor');
        if (!oldUsed.containsAll(used)) await setPref('used_template_ids', jsonEncode(({...oldUsed, ...used}.toList()..sort())));
      });

  /// Whether [id], picked earlier, is still one [nextTemplateId] could hand out now: unused, not live, and sharing no
  /// marker block with the quizzes it must stay apart from.
  Future<bool> templateIdFree(int id) async => (await _templateIdChoices()).contains(id);

  /// A random id within 1..62499 that was never used. The top markers carry `id ~/ 250` and the bottom ones
  /// `id % 250`, so the top of one sheet over the bottom of another (a folded sheet on another, in one camera
  /// pose) decodes to an id that is a quiz when both sheets share a block. To keep that from happening:
  /// first choice is an id whose high and low values no live or deleted quiz has; if the values run out, one that
  /// no live quiz has; then any unused id.
  Future<int> nextTemplateId() async {
    final fit = await _templateIdChoices();
    if (fit.isEmpty) throw StateError('no template ids left');
    return fit[random.nextInt(fit.length)];
  }

  Future<List<int>> _templateIdChoices() async {
    final (floor, used) = await usedTemplateIds();
    final live = await _liveIds();
    // id 0 is never used: the floor starts at 0
    bool free(int id) => id > floor && !used.contains(id) && !live.contains(id);
    List<int> fitting(Set<int> taken) {
      final highs = {for (final id in taken) id ~/ markerBlock}, lows = {for (final id in taken) id % markerBlock};
      return [
        for (var h = 0; h < markerBlock; h++)
          if (!highs.contains(h))
            for (var l = 0; l < markerBlock; l++)
              if (!lows.contains(l) && free(h * markerBlock + l)) h * markerBlock + l
      ];
    }

    for (final taken in [{...live, ...used}, live]) {
      final fit = fitting(taken);
      if (fit.isNotEmpty) return fit;
    }
    // shortcut: with about 250 live quizzes every high or low value is taken, so any unused id is handed out and a
    // mix of two of them can score silently again; upgrade by retiring finished quizzes' ids sooner.
    return [for (var id = 1; id <= maxTemplateId; id++) if (free(id)) id];
  }

  /// [retakeOf] is the original quiz when this one is a retake quiz.
  Future<void> addQuiz({required int id, required String name, required String templateJson, DateTime? quizDate, int? retakeOf}) =>
      into(quizzes).insert(QuizzesCompanion.insert(
          id: Value(id),
          name: name,
          templateJson: templateJson,
          quizDate: Value(quizDate),
          retakeOf: Value(retakeOf),
          createdAt: Value(DateTime.now())));

  Future<Quiz?> getQuiz(int id) => (select(quizzes)..where((q) => q.id.equals(id))).getSingleOrNull();

  /// A quiz is locked once it is printed or has a scanned sheet: sheets out there must never be read
  /// against a changed layout.
  static bool isLocked(Quiz q, {required bool scanned}) => q.printedAt != null || q.keySheetAt != null || scanned;

  static String _layoutOf(String templateJson) =>
      jsonEncode({...jsonDecode(templateJson) as Map<String, dynamic>, 'name': null, 'spec': null});

  /// A locked quiz cannot be edited: edit a copy instead. A new layout drops the key, which belongs to
  /// the old one; a new name keeps it.
  Future<void> updateQuiz(int id, {required String name, required String templateJson}) async {
    final q = await getQuiz(id);
    if (q == null) throw StateError('no quiz $id');
    final scanned = (await (select(sheets)..where((s) => s.quizId.equals(id))..limit(1)).get()).isNotEmpty;
    if (isLocked(q, scanned: scanned)) throw StateError('quiz $id is locked; copy it to edit');
    final sameLayout = _layoutOf(q.templateJson) == _layoutOf(templateJson);
    await transaction(() async {
      await (update(quizzes)..where((r) => r.id.equals(id))).write(QuizzesCompanion(
          name: Value(name), templateJson: Value(templateJson), keyJson: sameLayout ? const Value.absent() : const Value(null)));
      if (!sameLayout) await (update(quizSets)..where((s) => s.quizId.equals(id))).write(const QuizSetsCompanion(keyJson: Value(null)));
    });
  }

  static const setLetters = ['A', 'B', 'C', 'D'];

  /// Set B to D of the quiz, in order; empty for a quiz with one set.
  Future<List<QuizSet>> setsOf(int quizId) =>
      (select(quizSets)..where((s) => s.quizId.equals(quizId))..orderBy([(s) => OrderingTerm.asc(s.letter)])).get();

  Future<List<QuizSet>> allSets() => (select(quizSets)..orderBy([(s) => OrderingTerm.asc(s.letter)])).get();

  /// Makes the quiz have [count] sets, 1 to 4. The sets it keeps are left as they are. Throws [StateError], changing
  /// nothing, when a set that would go has a sheet. Allowed on a locked quiz: what was printed is Set A.
  Future<void> setSetCount(int quizId, int count) => transaction(() async {
        RangeError.checkValueInInterval(count, 1, setLetters.length, 'count');
        final now = await setsOf(quizId), keep = setLetters.sublist(1, count);
        final gone = [for (final s in now) if (!keep.contains(s.letter)) s];
        for (final s in gone) {
          final used = select(sheets)..where((r) => r.quizId.equals(quizId) & r.setLetter.equals(s.letter))..limit(1);
          if ((await used.get()).isNotEmpty) throw StateError('Set ${s.letter} of quiz $quizId has sheets');
          await (delete(quizSets)..where((r) => r.id.equals(s.id))).go();
        }
        await keepTemplateIds(0, {for (final s in gone) s.id});
        for (final letter in keep) {
          if (now.any((s) => s.letter == letter)) continue;
          await into(quizSets).insert(QuizSetsCompanion.insert(id: Value(await nextTemplateId()), quizId: quizId, letter: letter));
        }
      });

  /// Saves the key of one set; Set A (or null) is the quiz's own.
  Future<void> setSetKey(int quizId, String? letter, String keyJson) async {
    if (letter == null || letter == 'A') return setKey(quizId, keyJson);
    final n = await (update(quizSets)..where((s) => s.quizId.equals(quizId) & s.letter.equals(letter)))
        .write(QuizSetsCompanion(keyJson: Value(keyJson)));
    if (n == 0) throw StateError('quiz $quizId has no Set $letter');
  }

  /// The quiz whose sheet carries the number [id], and its set: null for Set A. Null if no quiz here has it.
  Future<(Quiz, String?)?> quizOfSheet(int id) async {
    if (await getQuiz(id) case final q?) return (q, null);
    final s = await (select(quizSets)..where((s) => s.id.equals(id))).getSingleOrNull();
    return s == null ? null : ((await getQuiz(s.quizId))!, s.letter);
  }

  /// Allowed on locked quizzes: points and scoring are not layout (spec 2026-12-14), so the template is not laid out
  /// again; the scores follow from the key and these.
  Future<void> setSections(int id, List<Map<String, dynamic>> sections) async {
    final q = await getQuiz(id);
    if (q == null) throw StateError('no quiz $id');
    final template = jsonDecode(q.templateJson) as Map<String, dynamic>;
    final spec = template['spec'] as Map<String, dynamic>?;
    if (spec == null) return;
    await (update(quizzes)..where((r) => r.id.equals(id)))
        .write(QuizzesCompanion(templateJson: Value(jsonEncode({...template, 'spec': {...spec, 'sections': sections}}))));
  }

  /// Allowed on locked quizzes: the name is not part of the layout, so the template is not laid out again.
  /// [instructions], if given, is the note printed on the sheet: kept in the spec, removed when blank. It is not layout either.
  Future<void> renameQuiz(int id, String name, {String? instructions}) async {
    final q = await getQuiz(id);
    if (q == null) throw StateError('no quiz $id');
    final template = jsonDecode(q.templateJson) as Map<String, dynamic>;
    await (update(quizzes)..where((r) => r.id.equals(id))).write(QuizzesCompanion(
        name: Value(name),
        templateJson: Value(jsonEncode({
          ...template,
          'name': name,
          if (template['spec'] case final Map<String, dynamic> spec)
            'spec': {...spec, 'name': name, 'instructions': ?instructions}..removeWhere((k, v) => k == 'instructions' && v == ''),
        }))));
  }

  Future<void> markPrinted(int id) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(printedAt: Value(DateTime.now())));

  /// Only when the teacher says no sheet came out of its first print.
  Future<void> unmarkPrinted(int id) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(const QuizzesCompanion(printedAt: Value(null)));

  /// A key sheet was printed: the layout is locked, or it would be read wrong. The answer sheets are still to print.
  Future<void> markKeySheet(int id) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(keySheetAt: Value(DateTime.now())));

  /// Only when the teacher says no sheet came out of its first print.
  Future<void> unmarkKeySheet(int id) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(const QuizzesCompanion(keySheetAt: Value(null)));

  /// Allowed on locked quizzes: the date is not part of the layout.
  Future<void> setQuizDate(int id, DateTime date) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(quizDate: Value(date)));

  Future<String?> getPref(String key) async =>
      (await (select(prefs)..where((p) => p.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setPref(String key, String value) =>
      into(prefs).insertOnConflictUpdate(PrefsCompanion.insert(key: key, value: value));

  Future<void> deletePref(String key) => (delete(prefs)..where((p) => p.key.equals(key))).go();

  Future<void> setKey(int id, String keyJson) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(keyJson: Value(keyJson)));

  Future<void> setPassPercent(int quizId, int percent) async {
    if (percent < 1 || percent > 100) throw ArgumentError.value(percent, 'percent', 'must be 1 to 100');
    await (update(quizzes)..where((r) => r.id.equals(quizId))).write(QuizzesCompanion(passPercent: Value(percent)));
  }

  /// The ids of the classes taking the quiz.
  Future<List<int>> classesOf(int quizId) async => (await (select(quizClasses)
            ..where((c) => c.quizId.equals(quizId))
            ..orderBy([(c) => OrderingTerm.asc(c.classListId)]))
          .get())
      .map((c) => c.classListId)
      .toList();

  /// The quizzes the class is taking.
  Future<List<Quiz>> quizzesOfClass(int classListId) async {
    final ids = await (select(quizClasses)..where((c) => c.classListId.equals(classListId))).map((c) => c.quizId).get();
    return (await (select(quizzes)..where((q) => q.id.isIn(ids))).get())..sort(compareMade);
  }

  /// A class that still has sheets on the quiz stays, whatever [classListIds] says: classesOf always covers them.
  /// A class deleted while the quiz form was open is skipped.
  Future<void> setQuizClasses(int quizId, List<int> classListIds) => transaction(() async {
        await (delete(quizClasses)..where((c) => c.quizId.equals(quizId))).go();
        final live = {for (final c in await allClassLists()) c.id};
        for (final id in classListIds.where(live.contains)) {
          await into(quizClasses).insert(QuizClassesCompanion.insert(quizId: quizId, classListId: id));
        }
        await customStatement(
            'INSERT OR IGNORE INTO quiz_classes (quiz_id, class_list_id) '
            'SELECT DISTINCT quiz_id, class_list_id FROM sheets WHERE quiz_id = ?',
            [quizId]);
      });

  /// Which try counts for the quiz and its retake quizzes: 'highest' or 'latest'; null until the teacher picks.
  Future<void> setRetakeRule(int quizId, String? rule) async {
    if (rule != null && rule != 'highest' && rule != 'latest') throw ArgumentError.value(rule, 'rule', "must be 'highest' or 'latest'");
    await (update(quizzes)..where((q) => q.id.equals(quizId))).write(QuizzesCompanion(retakeRule: Value(rule)));
  }

  /// The quizzes made as retakes of [quizId].
  Future<List<Quiz>> retakesOf(int quizId) async => (await (select(quizzes)..where((q) => q.retakeOf.equals(quizId))).get())..sort(compareMade);

  /// The marks on the quiz: student row id to 'excused' or 'exempt'.
  Future<Map<int, String>> marksFor(int quizId) async =>
      {for (final m in await (select(studentMarks)..where((m) => m.quizId.equals(quizId))).get()) m.studentRowId: m.mark};

  /// Marks the student 'excused' or 'exempt' on the quiz, or clears the mark with null. False, and nothing saved, when the quiz is a
  /// retake quiz (marks live on the original) or the student has a try on the quiz or its retake quizzes: a sheet overrides a mark.
  Future<bool> setMark(int quizId, int studentRowId, String? mark) async {
    if (mark != null && mark != 'excused' && mark != 'exempt') throw ArgumentError.value(mark, 'mark', "must be 'excused' or 'exempt'");
    return transaction(() async {
      if ((await getQuiz(quizId))?.retakeOf != null) return false;
      if (mark != null) {
        final ids = [quizId, for (final r in await retakesOf(quizId)) r.id];
        final tries = select(sheets)..where((s) => s.studentRowId.equals(studentRowId) & s.quizId.isIn(ids))..limit(1);
        if ((await tries.get()).isNotEmpty) return false;
      }
      final mine = delete(studentMarks)..where((m) => m.quizId.equals(quizId) & m.studentRowId.equals(studentRowId));
      await mine.go();
      if (mark != null) await into(studentMarks).insert(StudentMarksCompanion.insert(quizId: quizId, studentRowId: studentRowId, mark: mark));
      return true;
    });
  }

  /// The marks of the class's students: (quiz id, student row id) to 'excused' or 'exempt'.
  Future<Map<(int, int), String>> marksOfClass(int classListId) async {
    final q = select(studentMarks).join([innerJoin(students, students.id.equalsExp(studentMarks.studentRowId))])
      ..where(students.classListId.equals(classListId));
    return {for (final r in await q.get()) (r.read(studentMarks.quizId)!, r.read(studentMarks.studentRowId)!): r.read(studentMarks.mark)!};
  }

  /// Deletes the quiz and its sheets; the database deletes their photos, marks and assignments.
  /// Its retake quizzes stay, as quizzes of their own with their tries, or with [withRetakes] go too, with their sheets.
  Future<void> deleteQuiz(int quizId, {bool withRetakes = false}) => transaction(() async {
        if (withRetakes) {
          for (final r in await retakesOf(quizId)) {
            await keepTemplateIds(0, {for (final s in await setsOf(r.id)) s.id});
            await (delete(sheets)..where((s) => s.quizId.equals(r.id))).go();
            await (delete(quizzes)..where((q) => q.id.equals(r.id))).go();
            await keepTemplateIds(0, {r.id});
          }
        }
        // the freed quizzes keep the rule their tries were counted under
        await (update(quizzes)..where((q) => q.retakeOf.equals(quizId)))
            .write(QuizzesCompanion(retakeOf: const Value(null), retakeRule: Value((await getQuiz(quizId))?.retakeRule)));
        await keepTemplateIds(0, {for (final s in await setsOf(quizId)) s.id});
        await (delete(sheets)..where((s) => s.quizId.equals(quizId))).go();
        await (delete(quizzes)..where((q) => q.id.equals(quizId))).go();
        await keepTemplateIds(0, {quizId});
      });

  /// Deletes the class with its sheets and students; the database deletes the photos and assignments.
  /// Quizzes stay, with their other classes' sheets.
  Future<void> deleteClassList(int id) => transaction(() async {
        await (delete(sheets)..where((s) => s.classListId.equals(id))).go();
        await (delete(students)..where((s) => s.classListId.equals(id))).go();
        await (delete(classLists)..where((c) => c.id.equals(id))).go();
      });

  /// Off the class list and no longer matched by new scans; their sheets stay linked, so scores are kept.
  Future<void> removeStudent(int id) => (update(students)..where((s) => s.id.equals(id)))
      .write(StudentsCompanion(removedAt: Value(DateTime.now())));

  /// A new unprinted, undated quiz with the same questions, key, pass mark and classes, and no sheets.
  /// The layout does not depend on the id or name, so it is copied, not laid out again.
  Future<int> duplicateQuiz(int quizId, {required String name}) => transaction(() async {
        final q = await getQuiz(quizId);
        if (q == null) throw StateError('no quiz $quizId');
        final id = await nextTemplateId();
        final template = jsonDecode(q.templateJson) as Map<String, dynamic>;
        await into(quizzes).insert(QuizzesCompanion.insert(
          id: Value(id),
          name: name,
          templateJson: jsonEncode({
            ...template,
            'id': id,
            'name': name,
            if (template['spec'] case final Map<String, dynamic> spec) 'spec': {...spec, 'name': name},
          }),
          keyJson: Value(q.keyJson == null ? null : jsonEncode({...jsonDecode(q.keyJson!) as Map<String, dynamic>, 'template_id': id})),
          passPercent: Value(q.passPercent),
          createdAt: Value(DateTime.now()),
        ));
        await setQuizClasses(id, await classesOf(quizId));
        await copySets(quizId, id);
        return id;
      });

  /// Gives [to] the sets of [from], under new numbers, and with [keys] their keys.
  Future<void> copySets(int from, int to, {bool keys = true}) => transaction(() async {
        final sets = await setsOf(from);
        await setSetCount(to, sets.length + 1);
        for (final s in sets) {
          if (keys && s.keyJson != null) await setSetKey(to, s.letter, s.keyJson!);
        }
      });

  /// [load] now and again after every write to the database, for screens that show live data.
  // shortcut: reloads on every write, and sheetsFor reads every sheet's answers (the name crops are left out); upgrade when a quiz reaches
  // tens of thousands of sheets, by reloading only the quiz that changed.
  Stream<T> live<T>(Future<T> Function() load) async* {
    yield await load();
    // yield*, not await for: a cancel must stop it now, or a closed screen loads once more on the next write (and throws if its row was deleted).
    yield* tableUpdates().asyncMap((_) => load());
  }

  /// Newest first. Ids are random, so the order is when they were made, not their number.
  Future<List<Quiz>> allQuizzes() async => (await select(quizzes).get())..sort((a, b) => compareMade(b, a));

  Future<List<ClassList>> allClassLists() async => (await select(classLists).get())
    ..sort((a, b) {
      final c = compareNames(a.name, b.name);
      return c != 0 ? c : a.id.compareTo(b.id); // List.sort is not stable
    });

  Future<ClassList> getClassList(int id) => (select(classLists)..where((c) => c.id.equals(id))).getSingle();

  /// Leaves the colour as it is unless given one.
  Future<void> renameClassList(int id, String name, {String? color}) async {
    _checkColor(color);
    await (update(classLists)..where((c) => c.id.equals(id)))
        .write(ClassListsCompanion(name: Value(name), color: color == null ? const Value.absent() : Value(color)));
  }

  Future<bool> _any(TableInfo table, [Expression<bool>? where]) async {
    final n = countAll(filter: where);
    return (await (selectOnly(table)..addColumns([n])).getSingle()).read(n)! > 0;
  }

  /// What the Back up row and Home's reminder go by.
  Future<BackupState> backupState() async {
    final last = DateTime.tryParse(await getPref('last_backup_at') ?? '');
    final n = countAll(), oldest = sheets.createdAt.min();
    final query = selectOnly(sheets)..addColumns([n, oldest]);
    if (last != null) query.where(sheets.createdAt.isBiggerThanValue(last));
    final since = await query.getSingle();
    return (
      lastBackup: last,
      closedAt: DateTime.tryParse(await getPref('backup_card_closed_at') ?? ''),
      sheetsSince: since.read(n)!,
      oldestSince: since.read(oldest),
      hasData: await _any(quizzes) || await _any(classLists),
      phone: await _place('phone'),
      cloud: await _place('cloud'),
      lastWhere: (await getPref('last_backup_where') ?? '').split(',').where((w) => w.isNotEmpty).toSet(),
    );
  }

  Future<PlaceState> _place(String place) async => (
        set: await getPref('${place}_folder_uri') != null,
        lost: await getPref('${place}_folder_lost') == '1',
        error: await getPref('${place}_folder_error') == '1',
        editsKept: await getPref('${place}_gradebook_edits_kept'),
        savedAt: DateTime.tryParse(await getPref('${place}_last_saved_at') ?? ''),
      );

  /// A backup file now holds everything on the phone, or everything on it came from one: the reminder starts over.
  /// [at] is when the backup began reading the database. Sheets are stamped to the second, so one saved in that
  /// second or later must still count as new: the stamp is a second earlier.
  /// [where]: the places ('phone', 'cloud') the automatic backup wrote it into; none for a file shared by hand.
  Future<void> markBackedUp({DateTime? at, Iterable<String> where = const []}) => transaction(() async {
        await setPref('last_backup_at', (at?.subtract(const Duration(seconds: 1)) ?? DateTime.now()).toIso8601String());
        if (where.isNotEmpty) {
          await setPref('last_backup_where', where.join(','));
        } else {
          await deletePref('last_backup_where');
        }
        await (delete(prefs)..where((p) => p.key.equals('backup_card_closed_at'))).go();
      });

  /// Home's first-run steps: whether any class has a student, and whether any sheet was ever saved.
  Future<({bool student, bool sheet})> firstSteps() async {
    var sheet = await getPref('had_sheet') != null;
    if (!sheet && await _any(sheets, sheets.typed.equals(false))) {
      sheet = true;
      await setPref('had_sheet', '1'); // saved by an older version, or restored from its backup
    }
    return (student: await _any(students, students.removedAt.isNull()), sheet: sheet);
  }

  Future<List<Student>> allStudents({bool includeRemoved = false}) =>
      (select(students)..where((s) => includeRemoved ? const Constant(true) : s.removedAt.isNull())).get();

  Future<int> addClassList(String name, {String? color}) async {
    _checkColor(color);
    return into(classLists).insert(ClassListsCompanion.insert(name: name, color: Value(color)));
  }

  /// A removed student with this ID in the class comes back instead, with the new name and their sheets.
  /// Also gives the new student the class's unmatched sheets that clearly read their ID, the newest on each quiz:
  /// a sheet scanned before they were on the list would otherwise never be theirs.
  Future<int> addStudent({required int classListId, required String studentId, required String name}) async =>
      (await addStudents(classListId, [(studentId: studentId, name: name)])).single;

  /// [addStudent] for a whole list, in one transaction: the class's sheets are matched once at the end, not once per student.
  Future<List<int>> addStudents(int classListId, List<({String studentId, String name})> list) => transaction(() async {
        final before = await studentsIn(classListId, includeRemoved: true);
        final first = before.isEmpty; // a first roster was the class all along, even if it comes after the scanning
        final removed = [for (final s in before) if (s.removedAt != null) s];
        final ids = <int>[];
        for (final s in list) {
          final gone = studentWithId(removed, s.studentId);
          if (gone != null) {
            ids.add(gone.id);
            removed.remove(gone);
            await (update(students)..where((r) => r.id.equals(gone.id))).write(StudentsCompanion(name: Value(s.name), removedAt: const Value(null), leftAt: Value(gone.removedAt), backAt: Value(DateTime.now())));
          } else {
            ids.add(await into(students).insert(StudentsCompanion.insert(classListId: classListId, studentId: s.studentId, name: s.name, addedAt: Value(first ? null : DateTime.now()))));
          }
        }
        await _relinkSheets(classListId, ids.toSet());
        return ids;
      });

  /// Gives each of the students [ids] the class's unmatched sheets that clearly read their ID, the newest on each quiz.
  Future<void> _relinkSheets(int classListId, Set<int> ids) async {
    final classmates = await studentsIn(classListId);
    final classSheets = await sheetsOfClass(classListId);
    // a restored student already has their sheet on those quizzes: a rescan stays unmatched, for the teacher
    final done = {for (final s in classSheets) if (ids.contains(s.studentRowId)) (s.studentRowId, s.quizId)};
    for (final s in classSheets.reversed.where((s) => s.studentRowId == null)) {
      final read = clearlyReadId(s);
      final who = read == null ? null : studentWithId(classmates, read);
      if (who != null && ids.contains(who.id) && done.add((who.id, s.quizId))) await setSheetStudent(s.id, who.id);
    }
  }

  /// By name, as [foldName] sorts it: SQL's own order would put "Ángel" after "Zoe" and "ana".
  Future<List<Student>> studentsIn(int classListId, {bool includeRemoved = false}) async =>
      (await (select(students)..where((s) => s.classListId.equals(classListId) & (includeRemoved ? const Constant(true) : s.removedAt.isNull()))).get())
        ..sort((a, b) {
          final c = compareNames(a.name, b.name);
          return c != 0 ? c : a.id.compareTo(b.id); // List.sort is not stable
        });

  /// Throws [StudentIdTaken] if another student of the class, removed or not, has [studentId] (as [studentIdKey] sees it).
  Future<void> updateStudent(int id, {required String name, required String studentId}) => transaction(() async {
        final me = await (select(students)..where((s) => s.id.equals(id))).getSingle();
        for (final s in await studentsIn(me.classListId, includeRemoved: true)) {
          if (s.id != id && studentIdKey(s.studentId) == studentIdKey(studentId)) throw StudentIdTaken(s.name, s.removedAt != null);
        }
        await (update(students)..where((s) => s.id.equals(id))).write(StudentsCompanion(name: Value(name), studentId: Value(studentId)));
        await _relinkSheets(me.classListId, {id});
      });

  Future<int> addSheet({
    required int quizId,
    required int classListId,
    int? studentRowId,
    required String responsesJson,
    required String flagsJson,
    required String resolvedJson,
    Uint8List? nameCrop,
    Uint8List? photo,
    String? movedFrom,
    bool typed = false,
    String? setLetter,
  }) =>
      transaction(() async {
        if (!typed) await setPref('had_sheet', '1'); // for [firstSteps]; a typed result is not a scan
        final id = await into(sheets).insert(SheetsCompanion.insert(
          quizId: quizId,
          classListId: classListId,
          studentRowId: Value(studentRowId),
          responsesJson: responsesJson,
          flagsJson: flagsJson,
          resolvedJson: resolvedJson,
          nameCrop: Value(nameCrop),
          movedFrom: Value(movedFrom),
          setLetter: Value(setLetter),
        ));
        // scanning a class puts it on the quiz, so classesOf always covers the quiz's sheets
        await into(quizClasses).insert(QuizClassesCompanion.insert(quizId: quizId, classListId: classListId),
            mode: InsertMode.insertOrIgnore);
        if (photo != null) await into(sheetPhotos).insert(SheetPhotosCompanion.insert(sheetId: Value(id), webp: photo));
        return id;
      });

  /// Saves a typed result: the student's [responses], or only a [score], never both. Deletes the student's Excused or Exempt mark
  /// on the quiz (marks live on the original of a retake quiz).
  Future<int> addTypedSheet({required int quizId, required int classListId, required int studentRowId, Map<String, Object?>? responses, double? score, String? reason, String? setLetter}) {
    if ((responses == null) == (score == null)) throw ArgumentError('give either responses or a score');
    return transaction(() async {
      final root = (await getQuiz(quizId))?.retakeOf ?? quizId;
      await (delete(studentMarks)..where((m) => m.quizId.equals(root) & m.studentRowId.equals(studentRowId))).go();
      final all = responses == null ? <String, Object?>{} : await _everyQuestion(quizId, responses);
      final id = await addSheet(
          quizId: quizId, classListId: classListId, studentRowId: studentRowId, responsesJson: jsonEncode(all), flagsJson: '[]', resolvedJson: '{}', typed: true, setLetter: setLetter);
      await (update(sheets)..where((s) => s.id.equals(id)))
          .write(SheetsCompanion(typed: const Value(true), typedScore: Value(score), typedReason: Value(reason)));
      return id;
    });
  }

  /// Changes a typed result's answers or score, and its reason when [reason] is given (`Value(null)` clears it). The same sheet:
  /// never a new try. Throws [ArgumentError] on answers for a typed score or a score for typed answers.
  Future<void> updateTypedSheet(int sheetId, {Map<String, Object?>? responses, double? score, Value<String?> reason = const Value.absent()}) =>
      transaction(() async {
        final row = await (select(sheets)..where((s) => s.id.equals(sheetId) & s.typed.equals(true))).getSingle();
        final isScore = row.typedScore != null;
        if ((responses != null && isScore) || (score != null && !isScore)) throw ArgumentError('a typed result keeps its kind');
        await (update(sheets)..where((s) => s.id.equals(sheetId))).write(SheetsCompanion(
          responsesJson: responses == null ? const Value.absent() : Value(jsonEncode(await _everyQuestion(row.quizId, responses))),
          typedScore: score == null ? const Value.absent() : Value(score),
          typedReason: reason,
        ));
      });

  /// [responses] with every question of the quiz's sheet, blank (null) where none was given: grading only counts what is there.
  Future<Map<String, Object?>> _everyQuestion(int quizId, Map<String, Object?> responses) async {
    final quiz = (await getQuiz(quizId))!;
    final t = Template.fromJson(jsonDecode(quiz.templateJson) as Map<String, dynamic>);
    return {for (final q in t.questions) if (q.answerType != 'code') q.id: null, ...responses};
  }

  /// The student's typed result on this quiz itself, the newest; null if none.
  Future<SheetRow?> typedResultFor(int quizId, int studentRowId) => (select(sheets)
        ..where((s) => s.quizId.equals(quizId) & s.studentRowId.equals(studentRowId) & s.typed.equals(true))
        ..orderBy([(s) => OrderingTerm.desc(s.createdAt), (s) => OrderingTerm.desc(s.id)])
        ..limit(1))
      .getSingleOrNull();

  /// The sheet's evidence photo; null for a sheet scanned before photos were kept.
  Future<Uint8List?> sheetPhoto(int sheetId) async =>
      (await (select(sheetPhotos)..where((p) => p.sheetId.equals(sheetId))).getSingleOrNull())?.webp;

  /// The photo of the name the student wrote; null for a sheet with none.
  Future<Uint8List?> nameCrop(int sheetId) async =>
      (await (selectOnly(sheets)..addColumns([sheets.nameCrop])..where(sheets.id.equals(sheetId))).getSingleOrNull())?.read(sheets.nameCrop);

  /// The class of the newest scanned sheet on any quiz; null before the first scan.
  Future<int?> lastScannedClass() async => (await (selectOnly(sheets)
            ..addColumns([sheets.classListId])
            ..where(sheets.typed.equals(false))
            ..orderBy([OrderingTerm.desc(sheets.createdAt), OrderingTerm.desc(sheets.id)])
            ..limit(1))
          .getSingleOrNull())
      ?.read(sheets.classListId);

  /// The class's sheets on every quiz, oldest first, without their name crops: reports read them all on every reload.
  Future<List<SheetRow>> sheetsOfClass(int classListId) => _sheetRows(sheets.classListId.equals(classListId));

  /// Sheets matching [where], oldest first. The name crop (about 15 KB a sheet) is read only with [withCrop], for the screens
  /// that show it: lists reload on every save and don't need it.
  Future<List<SheetRow>> _sheetRows(Expression<bool> where, {bool withCrop = false}) {
    final q = selectOnly(sheets)
      ..addColumns([
        sheets.id, sheets.quizId, sheets.classListId, sheets.studentRowId, sheets.responsesJson, sheets.flagsJson,
        sheets.resolvedJson, sheets.movedFrom, sheets.createdAt, sheets.typed, sheets.typedScore, sheets.typedReason, sheets.setLetter,
        if (withCrop) sheets.nameCrop,
      ])
      ..where(where)
      ..orderBy([OrderingTerm.asc(sheets.id)]);
    return q
        .map((r) => SheetRow(
              id: r.read(sheets.id)!,
              quizId: r.read(sheets.quizId)!,
              classListId: r.read(sheets.classListId)!,
              studentRowId: r.read(sheets.studentRowId),
              responsesJson: r.read(sheets.responsesJson)!,
              flagsJson: r.read(sheets.flagsJson)!,
              resolvedJson: r.read(sheets.resolvedJson)!,
              nameCrop: withCrop ? r.read(sheets.nameCrop) : null,
              movedFrom: r.read(sheets.movedFrom),
              createdAt: r.read(sheets.createdAt)!,
              typed: r.read(sheets.typed)!,
              typedScore: r.read(sheets.typedScore),
              typedReason: r.read(sheets.typedReason),
              setLetter: r.read(sheets.setLetter),
            ))
        .get();
  }

  Future<void> deleteSheet(int id) => (delete(sheets)..where((s) => s.id.equals(id))).go();

  /// Moves the sheet to a class, matched to [studentRowId] (of that class) or not matched.
  Future<void> setSheetClass(int sheetId, int classListId, {int? studentRowId}) => transaction(() async {
        final sheet = await (select(sheets)..where((s) => s.id.equals(sheetId))).getSingle();
        await (update(sheets)..where((s) => s.id.equals(sheetId)))
            .write(SheetsCompanion(classListId: Value(classListId), studentRowId: Value(studentRowId)));
        await into(quizClasses).insert(QuizClassesCompanion.insert(quizId: sheet.quizId, classListId: classListId),
            mode: InsertMode.insertOrIgnore);
      });

  Future<void> setSheetStudent(int id, int studentRowId) => (update(sheets)..where((s) => s.id.equals(id)))
      .write(SheetsCompanion(studentRowId: Value(studentRowId)));

  Future<void> setResolved(int id, String resolvedJson) => (update(sheets)..where((s) => s.id.equals(id)))
      .write(SheetsCompanion(resolvedJson: Value(resolvedJson)));

  /// The quiz's sheets, oldest first. [withCrop] only for the check and sheet screens: see [_sheetRows].
  Future<List<SheetRow>> sheetsFor(int quizId, {bool withCrop = false}) => _sheetRows(sheets.quizId.equals(quizId), withCrop: withCrop);
}
