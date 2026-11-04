import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'db.g.dart';

const maxTemplateId = 62499; // 250 * 250 - 1, see ADR-0001

@DataClassName('Quiz')
class Quizzes extends Table {
  IntColumn get id => integer()(); // the template id
  TextColumn get name => text()();
  TextColumn get templateJson => text()();
  TextColumn get keyJson => text().nullable()();
  DateTimeColumn get printedAt => dateTime().nullable()();
  DateTimeColumn get quizDate => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ClassList')
class ClassLists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
}

@DataClassName('Student')
class Students extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get classListId => integer().references(ClassLists, #id)();
  TextColumn get studentId => text()(); // text: "004217" stays "004217"
  TextColumn get name => text()();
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
  BlobColumn get nameCrop => blob().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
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

class Prefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Quizzes, ClassLists, Students, Sheets, SheetPhotos, Prefs])
class AppDb extends _$AppDb {
  AppDb(super.e);
  AppDb.open(File file) : super(NativeDatabase(file));
  AppDb.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(quizzes, quizzes.quizDate);
            await m.addColumn(quizzes, quizzes.createdAt);
            await m.createTable(prefs);
            // date old quizzes by when they were printed, else their first scan, so Home can sort them
            await customStatement('UPDATE quizzes SET created_at = COALESCE(printed_at, '
                '(SELECT MIN(created_at) FROM sheets WHERE sheets.quiz_id = quizzes.id))');
          }
          if (from < 3) await m.createTable(sheetPhotos);
        },
        beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
      );

  /// Writes a whole copy of the database, photos included, to the new file [path].
  Future<void> backupTo(String path) => customStatement('VACUUM INTO ?', [path]);

  /// True if [path] is an intact BubbleLibre database this version of the app can open.
  Future<bool> isBackup(String path) async {
    try {
      await customStatement('ATTACH DATABASE ? AS backup', [path]);
    } catch (_) {
      return false;
    }
    Future<Object?> value(String pragma) async => (await customSelect('PRAGMA backup.$pragma').getSingle()).data.values.first;
    try {
      final rows = await customSelect("SELECT name FROM backup.sqlite_master WHERE type = 'table'").get();
      final tables = rows.map((r) => r.read<String>('name')).toSet();
      final version = await value('user_version') as int;
      return tables.containsAll(const ['quizzes', 'class_lists', 'students', 'sheets']) &&
          version >= 1 &&
          version <= schemaVersion &&
          await value('quick_check') == 'ok';
    } catch (_) {
      return false; // sqlite could not read it: not a database, or a damaged one
    } finally {
      await customStatement('DETACH DATABASE backup');
    }
  }

  /// max(existing) + 1, within 0..62499.
  Future<int> nextTemplateId() async {
    final maxId = quizzes.id.max();
    final top = await (selectOnly(quizzes)..addColumns([maxId])).map((r) => r.read(maxId)).getSingle();
    final next = (top ?? 0) + 1;
    if (next > maxTemplateId) throw StateError('no template ids left');
    return next;
  }

  Future<void> addQuiz({required int id, required String name, required String templateJson, DateTime? quizDate}) =>
      into(quizzes).insert(QuizzesCompanion.insert(
          id: Value(id),
          name: name,
          templateJson: templateJson,
          quizDate: Value(quizDate),
          createdAt: Value(DateTime.now())));

  Future<Quiz?> getQuiz(int id) => (select(quizzes)..where((q) => q.id.equals(id))).getSingleOrNull();

  /// A quiz is locked once it is printed, has a key or has a scanned sheet: sheets out there must
  /// never be read against a changed layout.
  static bool isLocked(Quiz q, {required bool scanned}) => q.printedAt != null || q.keyJson != null || scanned;

  /// A locked quiz cannot be edited: edit a copy instead. The key is dropped: it belongs to the old layout.
  Future<void> updateQuiz(int id, {required String name, required String templateJson}) async {
    final q = await getQuiz(id);
    if (q == null) throw StateError('no quiz $id');
    final scanned = (await (select(sheets)..where((s) => s.quizId.equals(id))..limit(1)).get()).isNotEmpty;
    if (isLocked(q, scanned: scanned)) throw StateError('quiz $id is locked; copy it to edit');
    await (update(quizzes)..where((r) => r.id.equals(id)))
        .write(QuizzesCompanion(name: Value(name), templateJson: Value(templateJson), keyJson: const Value(null)));
  }

  Future<void> markPrinted(int id) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(printedAt: Value(DateTime.now())));

  /// Allowed on locked quizzes: the date is not part of the layout.
  Future<void> setQuizDate(int id, DateTime date) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(quizDate: Value(date)));

  Future<String?> getPref(String key) async =>
      (await (select(prefs)..where((p) => p.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setPref(String key, String value) =>
      into(prefs).insertOnConflictUpdate(PrefsCompanion.insert(key: key, value: value));

  Future<void> setKey(int id, String keyJson) => (update(quizzes)..where((r) => r.id.equals(id)))
      .write(QuizzesCompanion(keyJson: Value(keyJson)));

  /// [load] now and again after every write to the database, for screens that show live data.
  // shortcut: reloads on every write and decodes crops each time; upgrade when classes exceed a few hundred sheets.
  Stream<T> live<T>(Future<T> Function() load) async* {
    yield await load();
    await for (final _ in tableUpdates()) {
      yield await load();
    }
  }

  Future<List<Quiz>> allQuizzes() => (select(quizzes)..orderBy([(q) => OrderingTerm.desc(q.id)])).get();

  Future<List<ClassList>> allClassLists() => (select(classLists)..orderBy([(c) => OrderingTerm.asc(c.name)])).get();

  Future<ClassList> getClassList(int id) => (select(classLists)..where((c) => c.id.equals(id))).getSingle();

  Future<void> renameClassList(int id, String name) =>
      (update(classLists)..where((c) => c.id.equals(id))).write(ClassListsCompanion(name: Value(name)));

  Future<List<Student>> allStudents() => select(students).get();

  Future<int> addClassList(String name) => into(classLists).insert(ClassListsCompanion.insert(name: name));

  Future<int> addStudent({required int classListId, required String studentId, required String name}) =>
      into(students).insert(
          StudentsCompanion.insert(classListId: classListId, studentId: studentId, name: name));

  Future<List<Student>> studentsIn(int classListId) => (select(students)
        ..where((s) => s.classListId.equals(classListId))
        ..orderBy([(s) => OrderingTerm.asc(s.name)]))
      .get();

  Future<int> addSheet({
    required int quizId,
    required int classListId,
    int? studentRowId,
    required String responsesJson,
    required String flagsJson,
    required String resolvedJson,
    Uint8List? nameCrop,
    Uint8List? photo,
  }) =>
      transaction(() async {
        final id = await into(sheets).insert(SheetsCompanion.insert(
          quizId: quizId,
          classListId: classListId,
          studentRowId: Value(studentRowId),
          responsesJson: responsesJson,
          flagsJson: flagsJson,
          resolvedJson: resolvedJson,
          nameCrop: Value(nameCrop),
        ));
        if (photo != null) await into(sheetPhotos).insert(SheetPhotosCompanion.insert(sheetId: Value(id), webp: photo));
        return id;
      });

  /// The sheet's evidence photo; null for a sheet scanned before photos were kept.
  Future<Uint8List?> sheetPhoto(int sheetId) async =>
      (await (select(sheetPhotos)..where((p) => p.sheetId.equals(sheetId))).getSingleOrNull())?.webp;

  Future<void> deleteSheet(int id) => (delete(sheets)..where((s) => s.id.equals(id))).go();

  Future<void> setSheetStudent(int id, int studentRowId) => (update(sheets)..where((s) => s.id.equals(id)))
      .write(SheetsCompanion(studentRowId: Value(studentRowId)));

  Future<void> setResolved(int id, String resolvedJson) => (update(sheets)..where((s) => s.id.equals(id)))
      .write(SheetsCompanion(resolvedJson: Value(resolvedJson)));

  Future<List<SheetRow>> sheetsFor(int quizId) =>
      (select(sheets)..where((s) => s.quizId.equals(quizId))..orderBy([(s) => OrderingTerm.asc(s.id)])).get();
}
