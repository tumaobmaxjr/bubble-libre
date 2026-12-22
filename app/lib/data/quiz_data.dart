/// What the screens show about quizzes and scanned sheets, computed from the database rows.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import '../engine/engine.dart';
import '../sheet/layout.dart';
import '../sheet/template.dart';
import 'db.dart';
import 'grade.dart';
import 'tries.dart';

/// Letter where the phone's region uses it, A4 elsewhere.
String defaultPaper(Locale locale) =>
    const {'US', 'CA', 'MX', 'PH'}.contains(locale.countryCode) ? 'letter' : 'a4';

/// Lays out [spec] (a quiz spec without an id) as a new quiz and returns its template id.
/// The spec is kept in the template under `spec`, so the quiz can be edited (or copied) later;
/// the engine ignores keys it does not know.
/// [retakeOf] makes it a retake quiz of that original.
/// [id] is one picked earlier (New quiz shows it on the preview); it is used while it is still free, else a new one is picked.
Future<int> createQuiz(AppDb db, Map<String, dynamic> spec, {DateTime? quizDate, int? id, int? retakeOf}) async {
  id = id != null && await db.templateIdFree(id) ? id : await db.nextTemplateId();
  await db.addQuiz(id: id, name: spec['name'] as String, templateJson: jsonEncode(templateFor(spec, id)), quizDate: quizDate, retakeOf: retakeOf);
  return id;
}

/// Re-lays out an unprinted quiz from an edited spec. Throws [LayoutError] if it does not fit.
Future<void> updateQuizSpec(AppDb db, int id, Map<String, dynamic> spec) =>
    db.updateQuiz(id, name: spec['name'] as String, templateJson: jsonEncode(templateFor(spec, id)));

/// [updateQuizSpec] where the questions stay the same, only the ID columns or the paper move: the keys still fit.
Future<void> updateQuizSpecKeepingKeys(AppDb db, int id, Map<String, dynamic> spec) => db.transaction(() async {
      final keys = await keysOf(db, (await db.getQuiz(id))!);
      await updateQuizSpec(db, id, spec);
      for (final l in keys.letters) {
        if (keys.jsonOf(l) case final key?) await db.setSetKey(id, l, key);
      }
    });

Map<String, dynamic> templateFor(Map<String, dynamic> spec, int id) =>
    {...layoutSheet({...spec, 'id': id}), 'spec': spec};

Map<String, dynamic>? specOf(Quiz q) => (jsonDecode(q.templateJson) as Map<String, dynamic>)['spec'] as Map<String, dynamic>?;

Template templateOf(Quiz q) => Template.fromJson(jsonDecode(q.templateJson) as Map<String, dynamic>);

final _parsedTemplates = <String, Template>{};

/// The template of every quiz and set by the number on its sheets. A template is parsed once per version of its row, so a scan does not
/// re-parse them all; one that changed or was deleted drops out of the cache here. A quiz whose template
/// can't be read is left out.
Future<Map<int, Template>> allTemplates(AppDb db) async {
  final fresh = <String, Template>{};
  final all = <int, Template>{};
  for (final q in await db.allQuizzes()) {
    try {
      all[q.id] = fresh[q.templateJson] = _parsedTemplates[q.templateJson] ?? templateOf(q);
    } catch (_) {
      // one unreadable quiz row (TemplateError, or not even JSON) must not stop the others being scanned
    }
  }
  _parsedTemplates..clear()..addAll(fresh);
  for (final s in await db.allSets()) {
    if (all[s.quizId] case final t?) all[s.id] = t.withId(s.id);
  }
  return all;
}

/// What to print for [quiz]: its sheet, or each set's with its letter.
Future<List<(Template, String?)>> sheetsOf(AppDb db, Quiz quiz) async {
  final t = templateOf(quiz), sets = await db.setsOf(quiz.id);
  return [(t, sets.isEmpty ? null : 'A'), for (final s in sets) (t.withId(s.id), s.letter)];
}

/// How many digits the sheet has for the Student ID.
int studentIdDigits(Quiz q) => specOf(q)?['student_id_digits'] as int? ?? 6;

/// The key's answer for [questionId] as text ('' if none); a list answer is joined with ', '.
String keyAnswer(String? keyJson, String questionId) {
  final k = (jsonDecode(keyJson ?? '{}')['questions'] as Map?)?[questionId] as Map?;
  if (k?['scoring'] == 'everyone') return 'Everyone';
  final a = k?['answer'];
  return a is List ? a.join(k?['scoring'] == 'any_of' ? ' or ' : ', ') : '${a ?? ''}';
}

/// Questions the student answers (the Student ID is not one).
int questionCount(Template t) => t.questions.where((q) => q.answerType != 'code').length;

String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

/// "A", "A and B", "A, B and C".
String joinNames(List<String> names) =>
    names.length == 1 ? names.single : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

/// 46.0 -> "46", 2.5 -> "2.5"
String fmtNum(double v) => (v - v.roundToDouble()).abs() < 1e-9 ? '${v.round()}' : v.toStringAsFixed(1);

/// The student's first name as the cards show it: "Reyes, Ana" and "Ana Reyes" both give "Ana".
String firstNameOf(String name) {
  final l = lastFirst(name), i = l.indexOf(',');
  return i < 0 ? l : l.substring(i + 1).trim();
}

/// What a typed result is called in the keep-which question: "a typed score (18/20)" or "typed answers".
String typedPhrase(Quiz quiz, SheetRow typed) {
  final score = typed.typedScore, key = typed.setLetter == null ? keyOf(quiz) : null; // another set's total is not at hand
  return score == null ? 'typed answers' : 'a typed score (${fmtNum(score)}${key == null ? '' : '/${fmtNum(maxScoreOf(key))}'})';
}

List<Flag> flagsFromJson(String s) => [
      for (final f in (jsonDecode(s) as List).cast<Map<String, dynamic>>())
        Flag(
          questionId: f['question'] as String,
          reason: f['reason'] as String,
          cells: [for (final c in (f['cells'] as List).cast<List>()) (c[0] as int, c[1] as int)],
          suggestion: f['suggestion'],
        )
    ];

/// The flags with their close-up crops (base64 PNG).
String flagsToJson(List<Flag> flags, [Map<String, Uint8List> crops = const {}]) => jsonEncode([
      for (final f in flags)
        {
          'question': f.questionId,
          'reason': f.reason,
          'cells': [for (final (r, c) in f.cells) [r, c]],
          'suggestion': f.suggestion,
          if (crops[f.questionId] case final crop?) 'crop_png': base64Encode(crop),
        }
    ]);

/// One scanned sheet with the teacher's checks applied.
class SheetView {
  SheetView(this.row, this.student, Map<String, dynamic>? key, {this.set}) {
    final resolved = jsonDecode(row.resolvedJson) as Map<String, dynamic>;
    responses = {...(jsonDecode(row.responsesJson) as Map<String, dynamic>), ...resolved};
    // A flag on the Student ID is checked by picking the student (the unmatched-student check).
    // An item everyone gets the point for needs no check: what was shaded on it changes nothing.
    final everyone = {
      for (final MapEntry(:key, :value) in ((key?['questions'] as Map?) ?? const {}).entries)
        if (value is Map && value['scoring'] == 'everyone') key
    };
    openFlags = [
      for (final f in flagsFromJson(row.flagsJson))
        if (f.questionId != 'student_id' && !resolved.containsKey(f.questionId) && !everyone.contains(f.questionId)) f
    ];
    final typed = row.typedScore;
    grade = key == null
        ? null
        : typed != null
            ? Grade(typed, maxScoreOf(key), const []) // no answers: item analysis finds no questions on it
            : gradeOf(responses, key, {for (final f in openFlags) f.questionId});
  }

  bool get typed => row.typed;
  double? get typedScore => row.typedScore;
  String? get typedReason => row.typedReason;

  /// A typed score above the key's total, after the key changed: to check, never shown as a score.
  bool get typedOverTotal => typedScore != null && grade != null && typedScore! > grade!.maxScore + 1e-9;

  final SheetRow row;

  /// 'A' to 'D' on a quiz with sets; null on a quiz with one.
  final String? set;
  final Student? student; // null until the sheet is matched to the class list
  late final Map<String, Object?> responses;
  late final List<Flag> openFlags;

  /// Flagged question id -> close-up PNG. Lazy: only the check screen looks at them.
  late final Map<String, Uint8List> crops = {
    for (final f in (jsonDecode(row.flagsJson) as List).cast<Map<String, dynamic>>())
      if (f['crop_png'] case final String png) f['question'] as String: base64Decode(png)
  };
  late final Grade? grade;

  /// Matched to a student still on the class list: what the scanned count counts.
  bool get onList => student != null && student!.removedAt == null;

  int get toCheck => openFlags.length + (student == null ? 1 : 0) + (typedOverTotal ? 1 : 0);

  /// Null while anything is left to check or there is no key: never a score that may be wrong.
  double? get score => toCheck > 0 ? null : grade?.score;

  double? get percent {
    final s = score, g = grade;
    // to 1e-9: thirds of a point that add up to exactly the pass mark can come out a hair under it
    return s == null || g == null || g.maxScore == 0 ? null : (100 * s / g.maxScore * 1e9).round() / 1e9;
  }

  String get status => score == null ? 'needs review' : 'ok';

  String get name => student == null ? 'Unknown student' : lastFirst(student!.name);

  /// The class list's ID, or what the engine read when the sheet is unmatched.
  String get studentId => student?.studentId ?? (responses['student_id'] as String? ?? '');
}

int _nameOrder(SheetView a, SheetView b) {
  final c = compareNames(a.name, b.name);
  return c != 0 ? c : a.row.id.compareTo(b.row.id); // List.sort is not stable
}

/// By name, unknown students last.
List<SheetView> byName(List<SheetView> sheets) =>
    [...sheets]..sort((a, b) => (a.student == null) != (b.student == null) ? (a.student == null ? 1 : -1) : _nameOrder(a, b));

/// By last name (see [lastNameKey]), then by name; unknown students last. The names themselves are shown as stored.
List<SheetView> byLastName(List<SheetView> sheets) => [...sheets]..sort((a, b) {
      if ((a.student == null) != (b.student == null)) return a.student == null ? 1 : -1;
      final c = lastNameKey(a.name).compareTo(lastNameKey(b.name));
      return c != 0 ? c : _nameOrder(a, b);
    });

Grade gradeOf(Map<String, Object?> responses, Map<String, dynamic> key, Set<String> flagged) =>
    grade({...responses}..remove('student_id'), key, flagged);

/// The step of a typed score: the greatest common divisor of the scored items' weights (1 with none), or 0.01 when a question
/// gives partial credit, so any total to 2 decimals can be reached.
double typedScoreStep(Map<String, dynamic> key) {
  final questions = ((key['questions'] ?? {}) as Map).values.cast<Map>();
  if (questions.any((q) => const {'partial', 'per_position', 'partial_right', 'partial_letters'}.contains(q['scoring']))) return 0.01;
  final hundredths = [
    for (final q in questions)
      if (q['scoring'] != 'record_only') (((q['points'] ?? 1) as num) * 100).round()
  ];
  return hundredths.isEmpty ? 1 : hundredths.reduce((a, b) => a.gcd(b)) / 100;
}

/// The most a sheet can score on [key].
double maxScoreOf(Map<String, dynamic> key) => gradeOf({for (final q in (key['questions'] as Map).keys) q as String: null}, key, {}).maxScore;

/// The quiz's key, each item filled in from its section where it sets nothing of its own: `points`, and for a
/// select-all section its `scoring` (with `options`, which partial_letters needs). Every grade reads it through here.
/// With sets this is Set A's: to grade a sheet, ask [QuizKeys] for its set's.
Map<String, dynamic>? keyOf(Quiz quiz) => _filledKey(quiz, quiz.keyJson);

Map<String, dynamic>? _filledKey(Quiz quiz, String? keyJson) {
  if (keyJson == null) return null;
  final key = jsonDecode(keyJson) as Map<String, dynamic>;
  final Map<String, dynamic>? spec;
  try {
    spec = specOf(quiz);
  } on FormatException {
    return key; // an unreadable template still has its key, as stored
  }
  final questions = key['questions'];
  if (spec == null || questions is! Map) return key;
  final sections = (spec['sections'] as List? ?? const []).cast<Map>();
  for (final MapEntry(key: qid, value: item) in questions.entries) {
    if (item is! Map || item['scoring'] == 'record_only') continue;
    final i = sectionOfQuestion(spec, qid as String);
    if (i == null) continue;
    final sec = sections[i];
    if (sec['points'] != null) item.putIfAbsent('points', () => sec['points']);
    if (sec['type'] == 'multi_select' && sec['scoring'] != null) item.putIfAbsent('scoring', () => sec['scoring']);
    if (item['scoring'] == 'partial_letters') item.putIfAbsent('options', () => sec['options']);
  }
  return key;
}

/// The keys of a quiz: one, or one for each of its sets (spec 2026-12-18).
class QuizKeys {
  QuizKeys(this.quiz, this.sets)
      : _json = {'A': quiz.keyJson, for (final s in sets) s.letter: s.keyJson},
        _keys = {'A': keyOf(quiz)} {
    for (final s in sets) {
      try {
        _keys[s.letter] = _filledKey(quiz, s.keyJson);
      } on FormatException {
        _keys[s.letter] = null; // damaged: its sheets wait for a key, the other sets still grade
      }
    }
  }

  final Quiz quiz;
  final List<QuizSet> sets;
  final Map<String, String?> _json;
  final Map<String, Map<String, dynamic>?> _keys;

  /// The key for a sheet's [letter]; null is Set A. A letter the quiz has no set for has no key, never Set A's.
  Map<String, dynamic>? of(String? letter) => _keys[letter ?? 'A'];
  String? jsonOf(String? letter) => _json[letter ?? 'A'];

  /// [r] graded with the key of its set.
  SheetView view(SheetRow r, Student? student) =>
      SheetView(r, student, of(r.setLetter), set: r.setLetter ?? (sets.isEmpty || r.typedScore != null ? null : 'A')); // a typed score was not asked its set

  List<String> get letters => [..._keys.keys];
  List<String> get missing => [for (final MapEntry(:key, :value) in _keys.entries) if (value == null) key];

  /// No set has a key.
  bool get none => missing.length == _keys.length;

  /// What the quiz is out of, when every set with a key agrees.
  double? get total {
    final all = {for (final k in _keys.values) if (k != null) maxScoreOf(k)};
    return all.length == 1 ? all.single : null;
  }
}

/// "1 of 3 sets has a key", for a quiz with sets.
String setKeysLine(QuizKeys keys) {
  final all = keys.letters.length, n = all - keys.missing.length;
  return n == all ? 'Every set has a key' : '$n of $all sets ${n == 1 ? 'has' : 'have'} a key';
}

Future<QuizKeys> keysOf(AppDb db, Quiz quiz) async => QuizKeys(quiz, await db.setsOf(quiz.id));

/// [keysOf] for many quizzes, by id, with one read of the sets.
Future<Map<int, QuizKeys>> keysOfAll(AppDb db, Iterable<Quiz> quizzes) async {
  final sets = <int, List<QuizSet>>{};
  for (final s in await db.allSets()) {
    (sets[s.quizId] ??= []).add(s);
  }
  return {for (final q in quizzes) q.id: QuizKeys(q, sets[q.id] ?? const [])};
}

/// The index of the section that holds [qid], by the numbering layout uses: sections in order, numbers from 1,
/// `count` numbers for a section of rows and one for numerical, matrix and ranking. Null if no section holds it.
int? sectionOfQuestion(Map<String, dynamic> spec, String qid) {
  final n = int.tryParse(qid.startsWith('q') ? qid.substring(1) : '');
  if (n == null) return null;
  var first = 1;
  final sections = spec['sections'] as List? ?? const [];
  for (var i = 0; i < sections.length; i++) {
    final s = sections[i] as Map;
    final size = splittable.contains(s['type']) ? (s['count'] as num).toInt() : 1;
    if (n < first + size) return i;
    first += size;
  }
  return null;
}

/// True if the quiz's template and key can be read.
bool quizParses(Quiz quiz) {
  try {
    templateOf(quiz);
    keyOf(quiz);
    return true;
  } catch (_) {
    return false;
  }
}

/// A sheet that can't be read, or null; [onBad] gets its key `s<id>` (the backup leaves it out and counts it).
SheetView? sheetViewOrNull(SheetRow r, Student? student, QuizKeys keys, void Function(String)? onBad) {
  try {
    return keys.view(r, student);
  } catch (_) {
    if (onBad == null) rethrow;
    onBad('s${r.id}');
    return null;
  }
}

/// [students] by row id, when the caller has them already. With [onBad], a sheet that can't be read is left out.
Future<List<SheetView>> sheetViews(AppDb db, Quiz quiz,
    {int? classListId, Map<int, Student>? students, void Function(String)? onBad, bool withCrop = false}) async {
  final byId = students ?? {for (final s in await db.allStudents(includeRemoved: true)) s.id: s};
  final keys = await keysOf(db, quiz);
  return [
    for (final r in await db.sheetsFor(quiz.id, withCrop: withCrop))
      if (classListId == null || r.classListId == classListId)
        ?sheetViewOrNull(r, byId[r.studentRowId], keys, onBad)
  ];
}

/// How far one class taking a quiz has got. [scanned] counts sheets matched to a student; [toCheck] counts
/// sheets with something left to check.
class ClassProgress {
  ClassProgress({required this.list, required this.scanned, required this.total, required this.toCheck, int? withResult, this.noStudents = false})
      : id = list.id,
        name = list.name,
        withResult = withResult ?? scanned;
  final ClassList list;
  final int id, scanned, total, toCheck;

  /// Students on the list with a result, scanned or typed: what is left to scan is counted from it.
  final int withResult;

  /// Nobody on the class list.
  final bool noStudents;
  final String name;

  /// Students with a typed result and no scan: a count shown after the scanned one.
  int get typed => typedOnly(withResult, scanned);

  int get left => total > withResult ? total - withResult : 0;
  bool get unfinished => left > 0 || toCheck > 0;
}

/// quizDate, else createdAt; date only. Null for old quizzes with neither.
DateTime? quizDay(Quiz quiz) {
  final d = quiz.quizDate ?? quiz.createdAt;
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// A sheet that puts its class on [quiz]: its own, not moved in from another quiz or class.
bool isOwnScan(SheetView s, Quiz quiz) => s.row.quizId == quiz.id && s.row.movedFrom == null;

/// Was [s] on the class list when the class took [quiz]? [classSheets] are every try of the class on it and its retake quizzes.
/// The class took it at its first own scan, else on the quiz's day. A student with a sheet was there.
bool wasOnList(Quiz quiz, Student s, Iterable<SheetView> classSheets) {
  final added = s.addedAt, left = s.leftAt, back = s.backAt;
  // no sheets, or only moved-in ones: the class has not taken it
  if (classSheets.every((c) => c.row.movedFrom != null) || classSheets.any((c) => c.row.studentRowId == s.id)) return true;
  DateTime? first;
  for (final c in classSheets) {
    if (isOwnScan(c, quiz) && (first == null || c.row.createdAt.isBefore(first))) first = c.row.createdAt;
  }
  final taken = first ?? quizDay(quiz);
  if (taken == null) return true;
  // shortcut: one gap only (a second removal overwrites it); keep a history if remove/re-add cycles matter.
  if (left != null && back != null && !taken.isBefore(left) && taken.isBefore(back)) return false;
  return added == null || !added.isAfter(taken);
}

class QuizSummary {
  QuizSummary(this.quiz, this.questions, this.classNames, this.sheets, {this.latestClass, this.classes = const [], this.retakeOfName, QuizKeys? keys}) : keys = keys ?? QuizKeys(quiz, const []);
  final Quiz quiz;
  final QuizKeys keys;

  /// "No key", or "1 of 3 keys" while a set has none; null when nothing is missing.
  String? get missingKey => keys.missing.isEmpty ? null : keys.none ? 'No key' : '${keys.letters.length - keys.missing.length} of ${keys.letters.length} keys';

  /// The original's name, when this is a retake quiz.
  final String? retakeOfName;

  /// "N sheets · retake of X" for a retake quiz with its own sheets: it shows this in place of progress, since its tries count with the original.
  String? get retakeLine => retakeOfName == null || own.isEmpty ? null : '${plural(own.length, 'sheet')} · retake of $retakeOfName';
  final int questions;
  final List<String> classNames;
  final List<SheetView> sheets;

  /// The class of the most recent sheet: how many of its students have a sheet matched.
  final ({String name, int scanned, int total, int typed})? latestClass;

  /// Every class taking the quiz, scanned yet or not.
  final List<ClassProgress> classes;

  DateTime? get day => quizDay(quiz);

  /// This quiz's own sheets, without its retake quizzes' (which [sheets] adds for counting tries).
  List<SheetView> get own => [for (final s in sheets) if (s.row.quizId == quiz.id) s];

  /// Own sheets with something left to check.
  int get toCheck => own.where((s) => s.toCheck > 0).length;

  bool hasSheets(ClassProgress c) => sheets.any((s) => s.row.classListId == c.id);
}

/// The most recent scanned sheet (newest, then highest id), or null if there are none: a typed result is not a scan.
SheetRow? latestSheet(List<SheetView> sheets) {
  final scans = [for (final s in sheets) if (!s.typed) s];
  return scans.isEmpty
    ? null
    : scans.map((s) => s.row).reduce((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return (c != 0 ? c : a.id.compareTo(b.id)) >= 0 ? a : b;
      });
}

/// Every quiz, or just [only].
Future<List<QuizSummary>> quizSummaries(AppDb db, {Quiz? only, void Function(String)? onBad}) async {
  final lists = {for (final c in await db.allClassLists()) c.id: c};
  final students = {for (final s in await db.allStudents(includeRemoved: true)) s.id: s};
  final onList = <int, List<Student>>{};
  for (final s in students.values.where((s) => s.removedAt == null)) {
    (onList[s.classListId] ??= []).add(s);
  }
  final out = <QuizSummary>[];
  final quizzes = only != null ? [only] : await db.allQuizzes();
  final keys = await keysOfAll(db, quizzes.where(quizParses));
  for (final q in quizzes) {
    if (onBad != null && !quizParses(q)) {
      onBad('q${q.id}');
      continue;
    }
    // the quiz's own sheets and its retake quizzes': a student with 2 tries is 1 scanned
    final sheets = await triesOfQuiz(db, q, students: students, onBad: onBad);
    final marks = await db.marksFor(q.id);
    // students on the list when the class took it, less the excused and exempt ones who have no sheet
    int totalOf(int classId) {
      final mine = sheets.where((s) => s.row.classListId == classId).toList();
      final there = [for (final s in onList[classId] ?? const <Student>[]) if (wasOnList(q, s, mine)) s];
      return there.length - markedStudents(marks, there, mine);
    }
    final classes = {for (final s in sheets) s.row.classListId}.map((id) => lists[id]?.name ?? '').toList()..sort(compareNames);
    ({String name, int scanned, int total, int typed})? latest;
    if (latestSheet(sheets) case final last?) {
      latest = (
        name: lists[last.classListId]?.name ?? '',
        scanned: scannedStudents(sheets.where((s) => s.row.classListId == last.classListId)),
        total: totalOf(last.classListId),
        typed: typedOnly(studentsWithResult(sheets.where((s) => s.row.classListId == last.classListId)), scannedStudents(sheets.where((s) => s.row.classListId == last.classListId))),
      );
    }
    out.add(QuizSummary(q, questionCount(templateOf(q)), classes, sheets, retakeOfName: q.retakeOf == null ? null : (await db.getQuiz(q.retakeOf!))?.name, latestClass: latest, keys: keys[q.id], classes: [
      for (final id in await db.classesOf(q.id))
        if (lists[id] case final list?)
          ClassProgress(
            list: list,
            scanned: scannedStudents(sheets.where((s) => s.row.classListId == id)),
            withResult: studentsWithResult(sheets.where((s) => s.row.classListId == id)),
            total: totalOf(id),
            toCheck: sheets.where((s) => s.row.classListId == id && s.toCheck > 0).length,
            noStudents: onList[id] == null,
          )
    ]));
  }
  return out;
}

String todo(QuizSummary q) {
  if (q.quiz.printedAt == null && q.sheets.isEmpty) return 'Not printed yet';
  if (q.keys.none) return 'Answer key not set';
  if (q.keys.missing.isNotEmpty) return setKeysLine(q.keys);
  final c = q.latestClass;
  return c == null ? 'Printed, key set' : '${c.scanned} of ${c.total} scanned${typedSuffix(c.typed)}';
}

/// The class to go on with: the unfinished one scanned last, else the first with no sheets yet. Null if all are finished.
ClassProgress? classToGoOn(QuizSummary quiz) {
  final left = quiz.classes.where((c) => c.unfinished).toList();
  if (left.isEmpty) return null;
  final lastLeft = latestSheet([
    for (final s in quiz.sheets) if (left.any((c) => c.id == s.row.classListId)) s
  ]);
  return left.firstWhere((c) => c.id == lastLeft?.classListId, orElse: () => left.first);
}

/// The quiz on Home's card: the most recent scan among quizzes with sheets left to scan or check, and its [classToGoOn].
({QuizSummary quiz, ClassProgress cls})? inProgress(List<QuizSummary> all) {
  // a retake quiz is never in progress itself: its tries are the original's progress
  final open = [for (final q in all) if (q.quiz.retakeOf == null && q.sheets.isNotEmpty && q.classes.any((c) => c.unfinished)) q];
  final last = latestSheet([for (final q in open) ...q.sheets]);
  if (last == null) return null;
  bool has(Iterable<SheetView> of) => of.any((s) => s.row.id == last.id);
  // the quiz the sheet belongs to, else the original whose tries it joins (a retake quiz that is not open itself)
  final quiz = open.where((q) => has(q.own)).firstOrNull ?? open.firstWhere((q) => has(q.sheets));
  return (quiz: quiz, cls: classToGoOn(quiz)!);
}

/// A Home row's one secondary line: class and sheets once marked, else questions and what comes next.
String homeLine(QuizSummary q) {
  final n = q.classNames.length;
  final line = q.retakeLine != null
      ? q.retakeLine!
      : q.sheets.isNotEmpty
      ? '${n == 1 ? q.classNames.single : plural(n, 'class', 'classes')} · ${plural(q.own.length, 'sheet')}'
      : '${plural(q.questions, 'question')} · ${todo(q).toLowerCase()}';
  return q.toCheck > 0 ? '$line · ${q.toCheck} to check' : line;
}

/// What Classes is sorted by: when a class last changed (Date, the default, newest first) or its name. With `down`: Date
/// newest first, Name Z to A.
enum ListOrder { date, name }

/// [lists] in [order]: ties go by id, which is made-order.
List<ClassList> sortedClasses(Iterable<ClassList> lists, ListOrder order, bool down) {
  int ascending(ClassList a, ClassList b) {
    final c = order == ListOrder.name
        ? compareNames(a.name, b.name)
        : (a.changedAt ?? DateTime(0)).compareTo(b.changedAt ?? DateTime(0));
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  return lists.toList()..sort(down ? (a, b) => ascending(b, a) : ascending);
}

/// Marked: quizzes with a sheet, newest first. Coming up: the rest, soonest first. Undated last in both.
({List<QuizSummary> comingUp, List<QuizSummary> done}) homeSections(List<QuizSummary> all) {
  // ties broken by the order the quizzes were made (ids are random): List.sort is not stable, and the list must not reshuffle
  int undatedLast(QuizSummary a, QuizSummary b) => (a.day == null ? 1 : 0) - (b.day == null ? 1 : 0);
  int soonestFirst(QuizSummary a, QuizSummary b) {
    final byDay = a.day == null || b.day == null ? undatedLast(a, b) : a.day!.compareTo(b.day!);
    return byDay != 0 ? byDay : compareMade(a.quiz, b.quiz);
  }
  int newestFirst(QuizSummary a, QuizSummary b) {
    final byDay = a.day == null || b.day == null ? undatedLast(a, b) : b.day!.compareTo(a.day!);
    return byDay != 0 ? byDay : compareMade(b.quiz, a.quiz);
  }
  return (
    comingUp: [for (final q in all) if (q.sheets.isEmpty) q]..sort(soonestFirst),
    done: [for (final q in all) if (q.sheets.isNotEmpty) q]..sort(newestFirst),
  );
}
