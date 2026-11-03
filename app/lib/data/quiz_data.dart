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

/// Letter where the phone's region uses it, A4 elsewhere.
String defaultPaper(Locale locale) =>
    const {'US', 'CA', 'MX', 'PH'}.contains(locale.countryCode) ? 'letter' : 'a4';

/// Lays out [spec] (a quiz spec without an id) as a new quiz and returns its template id.
/// The spec is kept in the template under `spec`, so the quiz can be edited (or copied) later;
/// the engine ignores keys it does not know.
Future<int> createQuiz(AppDb db, Map<String, dynamic> spec, {DateTime? quizDate}) async {
  final id = await db.nextTemplateId();
  await db.addQuiz(id: id, name: spec['name'] as String, templateJson: jsonEncode(templateFor(spec, id)), quizDate: quizDate);
  return id;
}

/// Re-lays out an unprinted quiz from an edited spec. Throws [LayoutError] if it does not fit.
Future<void> updateQuizSpec(AppDb db, int id, Map<String, dynamic> spec) =>
    db.updateQuiz(id, name: spec['name'] as String, templateJson: jsonEncode(templateFor(spec, id)));

Map<String, dynamic> templateFor(Map<String, dynamic> spec, int id) =>
    {...layoutSheet({...spec, 'id': id}), 'spec': spec};

Map<String, dynamic>? specOf(Quiz q) => (jsonDecode(q.templateJson) as Map<String, dynamic>)['spec'] as Map<String, dynamic>?;

Template templateOf(Quiz q) => Template.fromJson(jsonDecode(q.templateJson) as Map<String, dynamic>);

/// Questions the student answers (the Student ID is not one).
int questionCount(Template t) => t.questions.where((q) => q.answerType != 'code').length;

String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

/// 46.0 -> "46", 2.5 -> "2.5"
String fmtNum(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

List<Flag> flagsFromJson(String s) => [
      for (final f in (jsonDecode(s) as List).cast<Map<String, dynamic>>())
        Flag(
          questionId: f['question'] as String,
          reason: f['reason'] as String,
          cells: [for (final c in (f['cells'] as List).cast<List>()) (c[0] as int, c[1] as int)],
          suggestion: f['suggestion'],
        )
    ];

/// The flags with their close-up crops (base64 PNG): the crops are all that is kept of the photo.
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
  SheetView(this.row, this.student, Map<String, dynamic>? key) {
    final resolved = jsonDecode(row.resolvedJson) as Map<String, dynamic>;
    responses = {...(jsonDecode(row.responsesJson) as Map<String, dynamic>), ...resolved};
    // A flag on the Student ID is checked by picking the student (the unmatched-student check).
    openFlags = [
      for (final f in flagsFromJson(row.flagsJson))
        if (f.questionId != 'student_id' && !resolved.containsKey(f.questionId)) f
    ];
    crops = {
      for (final f in (jsonDecode(row.flagsJson) as List).cast<Map<String, dynamic>>())
        if (f['crop_png'] case final String png) f['question'] as String: base64Decode(png)
    };
    grade = key == null ? null : gradeOf(responses, key, {for (final f in openFlags) f.questionId});
  }

  final SheetRow row;
  final Student? student; // null until the sheet is matched to the class list
  late final Map<String, Object?> responses;
  late final List<Flag> openFlags;
  late final Map<String, Uint8List> crops; // flagged question id -> close-up PNG
  late final Grade? grade;

  int get toCheck => openFlags.length + (student == null ? 1 : 0);

  /// Null while anything is left to check or there is no key: never a score that may be wrong.
  double? get score => toCheck > 0 ? null : grade?.score;

  double? get percent {
    final s = score, g = grade;
    return s == null || g == null || g.maxScore == 0 ? null : 100 * s / g.maxScore;
  }

  String get status => score == null ? 'needs review' : 'ok';

  String get name => student?.name ?? 'Unknown student';

  /// The class list's ID, or what the engine read when the sheet is unmatched.
  String get studentId => student?.studentId ?? (responses['student_id'] as String? ?? '');
}

/// By name, unknown students last.
List<SheetView> byName(List<SheetView> sheets) => [...sheets]..sort((a, b) => (a.student == null) != (b.student == null)
    ? (a.student == null ? 1 : -1)
    : a.name.toLowerCase().compareTo(b.name.toLowerCase()));

Grade gradeOf(Map<String, Object?> responses, Map<String, dynamic> key, Set<String> flagged) =>
    grade({...responses}..remove('student_id'), key, flagged);

Future<List<SheetView>> sheetViews(AppDb db, Quiz quiz, {int? classListId}) async {
  final students = {for (final s in await db.allStudents()) s.id: s};
  final key = quiz.keyJson == null ? null : jsonDecode(quiz.keyJson!) as Map<String, dynamic>;
  return [
    for (final r in await db.sheetsFor(quiz.id))
      if (classListId == null || r.classListId == classListId) SheetView(r, students[r.studentRowId], key)
  ];
}

class QuizSummary {
  QuizSummary(this.quiz, this.questions, this.classNames, this.sheets);
  final Quiz quiz;
  final int questions;
  final List<String> classNames;
  final List<SheetView> sheets;

  int get toCheck => sheets.fold(0, (n, s) => n + s.toCheck);

  /// Mean percent of the sheets with a final score, or null if there are none.
  double? get average {
    final p = [for (final s in sheets) ?s.percent];
    return p.isEmpty ? null : p.reduce((a, b) => a + b) / p.length;
  }
}

Future<List<QuizSummary>> quizSummaries(AppDb db) async {
  final lists = {for (final c in await db.allClassLists()) c.id: c.name};
  final out = <QuizSummary>[];
  for (final q in await db.allQuizzes()) {
    final sheets = await sheetViews(db, q);
    final classes = {for (final s in sheets) s.row.classListId}.map((id) => lists[id] ?? '').toList()..sort();
    out.add(QuizSummary(q, questionCount(templateOf(q)), classes, sheets));
  }
  return out;
}
