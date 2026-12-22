import '../../data/class_dashboard.dart';
import '../../data/db.dart';
import '../../data/quiz_data.dart';
import '../../data/report.dart';
import '../../data/stats.dart';
import '../../data/tries.dart';
import 'parts.dart';

/// A quiz's most missed question for the Item analysis tab; [top] is null when nothing is scored yet.
typedef HardLine = ({ItemFinding? top, int below, int sheets});

/// Everything the class dashboard shows, read in one go.
class DashboardData {
  DashboardData(this.list, this.reports, this.quizzes, this.hard, this.quizCount);

  final ClassList list;

  /// The active students, with a row for each quiz of the class.
  final List<StudentReport> reports;

  /// Oldest first, numbered from 1 by place in the class.
  final List<QuizEntry> quizzes;
  final Map<int, HardLine> hard;

  /// Every quiz the class is on: more than [quizzes] when the class has no students yet.
  final int quizCount;

  /// The target a question is held to on the Item analysis tab, whatever the pass mark.
  static const hardTarget = 75;

  /// The newest quiz with a sheet, else the newest.
  QuizEntry? get latest => quizzes.where((q) => q.summary.withResult + q.summary.toCheck > 0).lastOrNull ?? quizzes.lastOrNull;
}

Future<DashboardData> loadDashboard(AppDb db, int classListId) async {
  final list = await db.getClassList(classListId);
  final reports = await classReports(db, classListId);
  final byId = {for (final s in await db.studentsIn(classListId, includeRemoved: true)) s.id: s};
  final quizzes = <QuizEntry>[];
  final hard = <int, HardLine>{};
  // Every student has a row for every quiz of the class, oldest first: that is the list.
  final all = reports.isEmpty ? <Quiz>[] : [for (final r in reports.first.rows) r.quiz];
  final sheetsOf = [for (final quiz in all) await sheetViews(db, quiz, classListId: classListId, students: byId)];
  // every try, on the quiz and on its retake quizzes
  final triesOf = [for (final quiz in all) await triesOfQuiz(db, quiz, classListId: classListId, students: byId)];
  final keys = await keysOfAll(db, all);
  for (final (i, quiz) in all.indexed) {
    // a student with 2 tries is analysed once: on the quiz where their counted try is, if it is this one
    final sheets = [for (final s in countedSheets(triesOf[i], quiz.retakeRule)) if (s.row.quizId == quiz.id) s];
    // A newer quiz with no sheet from the class yet does not make an older one Done.
    final newer = hasNewer(quiz, [for (final (j, o) in all.indexed) if (sheetsOf[j].any((s) => isOwnScan(s, o))) o]);
    final there = reports.where((r) => wasOnList(quiz, r.student, triesOf[i])).toList();
    final marked = there.where((r) => r.rows[i].result == ReportResult.excused || r.rows[i].result == ReportResult.exempt).length;
    quizzes.add((number: i + 1, quiz: quiz, summary: summarize(triesOf[i], there.length, quiz.passPercent, marked: marked, rule: quiz.retakeRule, retake: quiz.retakeOf != null), newerExists: newer));
    final sets = itemAnalysisOrEmpty(keys[quiz.id]!, sheets);
    final hardest = hardestOfSets(sets);
    hard[quiz.id] = (
      top: hardest == null ? null : finding(hardest.item, keys[quiz.id]!.jsonOf(hardest.set), set: hardest.set),
      below: sets.expand((s) => s.items).where((s) => s.percent < DashboardData.hardTarget).length,
      sheets: sheetsOf[i].length,
    );
  }
  return DashboardData(list, reports, quizzes, hard, (await db.quizzesOfClass(classListId)).length);
}

/// A quiz whose questions cannot be read has nothing to analyse, instead of stopping the dashboard.
List<({String? set, List<ItemStat> items})> itemAnalysisOrEmpty(QuizKeys keys, List<SheetView> sheets) {
  try {
    return itemAnalysisBySet(keys, sheets, templateOf(keys.quiz));
  } catch (_) {
    return const [];
  }
}
