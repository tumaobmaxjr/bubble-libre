import '../../data/class_dashboard.dart';
import '../../data/db.dart';
import '../../data/quiz_data.dart';
import '../../data/report.dart';
import '../../data/stats.dart';
import 'parts.dart';

/// A quiz's hardest question for the Hard questions tab; [top] is null when nothing is scored yet.
typedef HardLine = ({ItemFinding? top, int below, int sheets});

/// Everything the class dashboard shows, read in one go.
class DashboardData {
  DashboardData(this.list, this.reports, this.quizzes, this.hard);

  final ClassList list;

  /// The active students, with a row for each quiz of the class.
  final List<StudentReport> reports;

  /// Oldest first, numbered from 1 by place in the class.
  final List<QuizEntry> quizzes;
  final Map<int, HardLine> hard;

  /// The target a question is held to on the Hard questions tab, whatever the pass mark.
  static const hardTarget = 75;

  /// The newest quiz with a sheet, else the newest.
  QuizEntry? get latest => quizzes.where((q) => q.summary.scanned + q.summary.toCheck > 0).lastOrNull ?? quizzes.lastOrNull;
}

Future<DashboardData> loadDashboard(AppDb db, int classListId) async {
  final list = await db.getClassList(classListId);
  final reports = await classReports(db, classListId);
  final byId = {for (final s in await db.studentsIn(classListId, includeRemoved: true)) s.id: s};
  final quizzes = <QuizEntry>[];
  final hard = <int, HardLine>{};
  // Every student has a row for every quiz of the class, oldest first: that is the list.
  final all = reports.isEmpty ? <Quiz>[] : [for (final r in reports.first.rows) r.quiz];
  for (final (i, quiz) in all.indexed) {
    final sheets = await sheetViews(db, quiz, classListId: classListId, students: byId);
    quizzes.add((number: i + 1, quiz: quiz, summary: summarize(sheets, reports.length, quiz.passPercent), newerExists: i < all.length - 1));
    final items = itemAnalysisOrEmpty(quiz, sheets);
    final hardest = hardestFirst(items);
    hard[quiz.id] = (
      top: hardest.isEmpty ? null : finding(hardest.first, quiz.keyJson),
      below: items.where((s) => s.percent < DashboardData.hardTarget).length,
      sheets: sheets.length,
    );
  }
  return DashboardData(list, reports, quizzes, hard);
}

/// A quiz whose questions cannot be read has nothing to analyse, instead of stopping the dashboard.
List<ItemStat> itemAnalysisOrEmpty(Quiz quiz, List<SheetView> sheets) {
  try {
    return itemAnalysis(sheets, templateOf(quiz));
  } catch (_) {
    return const [];
  }
}
