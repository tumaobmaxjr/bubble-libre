import 'package:flutter/material.dart';

import '../../data/class_dashboard.dart';
import '../../data/db.dart' show lastFirst;
import '../../data/quiz_data.dart' show fmtNum;
import '../../data/report.dart';
import '../../theme.dart';
import '../../widgets/board_icons.dart';
import '../../widgets/charts.dart' show shownPercent;
import '../../widgets/page.dart' show EmptyNote, InfoNote, missedZeroNote;
import '../../widgets/search_field.dart';
import '../../widgets/status_pill.dart';
import 'parts.dart';

/// The No. column: 28 wide, wider with big text so "No." stays whole.
double numWidth(BuildContext context) => 28 * (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1, double.infinity);

// The board's table: No. and Student stay put, the quiz columns scroll sideways.
const _nameWidth = 150.0, _cellWidth = 60.0, _tailWidth = 22.0;

/// A sliver that stays under the tabs while the page scrolls.
class PinnedBar extends SliverPersistentHeaderDelegate {
  const PinnedBar({required this.extent, required this.child});

  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;
  @override
  bool shouldRebuild(PinnedBar old) => true;
}

/// The Students tab's controls: search, Show scores, and the sort and filter chips.
class StudentControls extends StatelessWidget {
  const StudentControls({
    super.key,
    required this.reports,
    required this.scores,
    required this.search,
    required this.onSearch,
    required this.onScores,
    required this.toCheckOnly,
    required this.missingOnly,
    required this.onToCheck,
    required this.onMissing,
  });

  final List<StudentReport> reports;
  final bool scores, toCheckOnly, missingOnly;
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final VoidCallback onScores, onToCheck, onMissing;

  @override
  Widget build(BuildContext context) {
    final toCheck = reports.where(needsCheck).length, missing = reports.where(isMissing).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // The fields are 48 to tap but drawn 40 and 34: the padding takes the difference off.
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
        child: Row(spacing: 8, children: [
          Expanded(child: SearchField(hint: 'Name or ID', label: 'Find a student by name or ID', height: 40, controller: search, onChanged: onSearch)),
          DashChip(scores ? 'Hide scores' : 'Show scores', selected: scores, padding: 10, onTap: onScores),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
        child: Semantics(
          container: true,
          label: 'Sort and filter students',
          child: Wrap(spacing: 8, children: [
            DashChip('Last name', icon: BoardIcons.sort, selected: true, say: 'Sorted by last name'),
            DashChip('To check $toCheck', icon: BoardIcons.flag, selected: toCheckOnly, onTap: onToCheck),
            DashChip('Missing $missing', icon: BoardIcons.person, selected: missingOnly, onTap: onMissing),
          ]),
        ),
      ),
    ]);
  }
}

/// The table's header: No., Student, then a short name for each quiz. [controller] is the body's, followed so both scroll together.
class StudentColumns extends StatelessWidget {
  /// A quiz's header text: its short name, or its full name when another quiz of the class has the same short name.
  static List<String> labels(List<QuizEntry> quizzes) {
    final shorts = [for (final q in quizzes) shortQuizName(q.quiz.name)];
    return [for (final (i, q) in quizzes.indexed) shorts.where((s) => s == shorts[i]).length > 1 ? q.quiz.name.trim() : shorts[i]];
  }

  /// The pinned height: 6 above the header, which is 30 high, or two lines when a name is too long for one.
  static double extent(BuildContext context, List<QuizEntry> quizzes) {
    final scale = MediaQuery.textScalerOf(context).scale(12);
    final perLine = (_cellWidth - 4) / (scale * .6); // about how many characters of 12/700 fit
    final lines = labels(quizzes).any((l) => l.length > perLine) ? 2 : 1;
    return 6 + (scale * 1.3 * lines + 6).clamp(30, double.infinity);
  }

  const StudentColumns(this.quizzes, {super.key, required this.controller});

  final List<QuizEntry> quizzes;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = sheetText(12, weight: FontWeight.w700, color: p.muted);
    final labels = StudentColumns.labels(quizzes);
    return Container(
      color: p.paper,
      padding: const EdgeInsets.only(top: 6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.ink))),
        child: Row(children: [
          SizedBox(width: numWidth(context), child: Padding(padding: const EdgeInsets.only(right: 6), child: Text('No.', textAlign: TextAlign.right, style: style))),
          SizedBox(width: _nameWidth, child: Padding(padding: const EdgeInsets.only(left: 4), child: Text('Student', style: style))),
          Expanded(
            child: SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(), // follows the rows below
              child: Row(children: [
                for (final (i, q) in quizzes.indexed)
                  SizedBox(
                    width: _cellWidth,
                    // Long press says which quiz it is in full; a screen reader gets the full name too.
                    child: Semantics(
                      label: q.quiz.name,
                      excludeSemantics: true,
                      child: Tooltip(
                        message: q.quiz.name,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Center(child: Text(labels[i], maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: style)),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: _tailWidth),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// One cell of the table.
class StudentCell extends StatelessWidget {
  const StudentCell(this.row, {super.key, required this.scores, this.onMark, this.onTries});

  final ReportRow row;
  final bool scores;

  /// Opens the mark sheet: given for a cell with no sheet, where the tap marks instead of opening the summary.
  final VoidCallback? onMark;

  /// Opens the tries list: given for a cell with more than one try.
  final VoidCallback? onTries;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = cellOf(row.result, scores: scores);
    final cell = SizedBox(
      width: _cellWidth,
      height: onMark == null && onTries == null ? null : studentRowHeight(context),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        switch (v.cell) {
          Cell.check => BoardIcons.check(size: 18, color: p.ink, stroke: 2.2),
          Cell.score => FittedBox(
              fit: BoxFit.scaleDown,
              // a retake quiz of another length: the count can't share the column, so a percent
              child: Text(row.asPercent ? '${shownPercent(row.percent!, row.quiz.passPercent)}%' : fmtNum(row.right!),
                  style: sheetText(16, weight: FontWeight.w800, tabular: true, color: v.below ? p.red : p.ink)),
            ),
          Cell.tile => const ToCheckTile(),
          // a Missed 0, with scores shown
          Cell.missed when scores && row.countsAsZero => FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('0', style: sheetText(16, weight: FontWeight.w800, tabular: true, color: p.red).copyWith(height: 1.1)),
              Text('Missed', style: sheetText(11, weight: FontWeight.w700, color: p.muted)),
            ]),
          ),
          Cell.missed => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text('Missed', style: sheetText(13, weight: FontWeight.w700, color: p.muted))),
          ),
          Cell.dash => Text('–', style: sheetText(16, color: p.muted)),
          Cell.excused || Cell.exempt => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(7)),
                child: Text(v.cell == Cell.excused ? 'Excused' : 'Exempt', style: sheetText(12, weight: FontWeight.w700, color: p.muted)),
              ),
            ),
          ),
        },
        if (row.tries > 1) TriesMark(row.tries, compact: true),
        ]),
      ),
    );
    return onMark == null && onTries == null ? cell : InkWell(onTap: onMark ?? onTries, child: cell);
  }

  /// In words, for a screen reader.
  String say() {
    final v = cellOf(row.result, scores: scores);
    final what = switch (v.cell) {
      Cell.check => 'scanned',
      Cell.score => '${row.asPercent ? '${shownPercent(row.percent!, row.quiz.passPercent)} percent' : '${fmtNum(row.right!)} of ${fmtNum(row.total!)}'}${v.below ? ', below pass' : ''}',
      Cell.tile => 'to check',
      Cell.missed => scores && row.countsAsZero ? 'Missed, counts as 0' : 'missed',
      Cell.dash => row.result == ReportResult.noKey ? 'no key yet' : row.notOnList ? 'not on the list yet' : 'not scanned yet',
      Cell.excused => 'excused',
      Cell.exempt => 'exempt',
    };
    return '${row.quiz.name}, $what${row.tries > 1 ? ', ${row.tries} tries' : ''}';
  }
}

/// The height of a student's row: 50, more when the text is big.
double studentRowHeight(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  return (scaler.scale(15) * 1.35 + scaler.scale(12) * 1.35 + 6).clamp(50, double.infinity);
}

/// The fixed part of a student's row: number, name and ID, and the way to their summary.
class StudentTableRow extends StatelessWidget {
  const StudentTableRow(this.report, {super.key, required this.number, required this.cells, required this.onTap});

  final StudentReport report;
  final int number;
  final List<StudentCell> cells;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '$number. ${lastFirst(report.student.name)}, ID ${report.student.studentId}. ${[for (final c in cells) c.say()].join('. ')}',
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: studentRowHeight(context),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
          child: Row(children: [
            SizedBox(
              width: numWidth(context),
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text('$number', textAlign: TextAlign.right, style: sheetText(12, weight: FontWeight.w700, color: p.muted, tabular: true)),
              ),
            ),
            SizedBox(
              width: _nameWidth,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(lastFirst(report.student.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(report.student.studentId, style: sheetText(12, color: p.muted, tabular: true))),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// What the cells mean, at the end of the list.
class StudentLegend extends StatelessWidget {
  const StudentLegend({super.key, required this.scores, this.tries = 0, this.percents = false, this.zeros = false});

  final bool scores;

  /// The most tries any student has on a quiz here, and whether any cell is a percent: the legend explains only what shows.
  final int tries;
  final bool percents;

  /// Any cell is a Missed 0: the legend and the note say what it is.
  final bool zeros;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = sheetText(12, color: p.muted);
    final legend = Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 0),
      child: ExcludeSemantics(
        child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (scores)
            Text.rich(TextSpan(children: [TextSpan(text: 'Red', style: sheetText(12, weight: FontWeight.w700, color: p.red)), const TextSpan(text: ': below pass')]), style: style)
          else
            Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [BoardIcons.check(size: 14, color: p.muted), Text('scanned', style: style)]),
          Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            Container(
              width: 18,
              height: 16,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(4)),
              child: BoardIcons.flag(size: 11, color: p.onNeedsYou),
            ),
            Text('to check', style: style),
          ]),
          Text('Missed: no sheet', style: style),
          if (zeros)
            Text.rich(TextSpan(children: [TextSpan(text: '0', style: sheetText(12, weight: FontWeight.w700, color: p.red)), const TextSpan(text: ' Missed: counts as 0')]), style: style),
          if (tries > 1)
            Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
              BoardIcons.copy(size: 12, color: p.muted, stroke: 2.4),
              Text('2: tries, the score shown counts', style: style),
            ]),
          if (percents) Text('%: counted try is a retake quiz of a different length', style: style),
        ]),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [legend, if (zeros) const InfoNote(missedZeroNote)]),
    );
  }
}

/// The Students tab: every student shown, numbered, with the quiz columns scrolling sideways beside the fixed names.
List<Widget> studentRows(
  BuildContext context, {
  required List<StudentReport> shown,
  required Map<int, int> numbers,
  required bool scores,
  required ScrollController controller,
  required ValueChanged<StudentReport> onOpen,
  required void Function(StudentReport, ReportRow) onMark,
  void Function(StudentReport, ReportRow)? onTries,
}) {
  if (shown.isEmpty) return const [EmptyNote('No student matches.')];
  // shortcut: every row and cell is built; upgrade to lazy rows with one shared sideways scroll when classes pass about 100.
  final p = context.palette;
  final height = studentRowHeight(context);
  final cells = {for (final r in shown) r: [for (final x in r.rows) StudentCell(x, scores: scores, onMark: markable(x) ? () => onMark(r, x) : null, onTries: x.tries > 1 && onTries != null ? () => onTries(r, x) : null)]};
  return [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Column(children: [
        for (final r in shown) StudentTableRow(r, number: numbers[r.student.id]!, cells: cells[r]!, onTap: () => onOpen(r)),
      ]),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            child: Column(children: [
              for (final r in shown)
                ExcludeSemantics(
                  child: InkWell(
                    onTap: () => onOpen(r),
                    child: Container(
                      width: (cells[r]!.length * _cellWidth + _tailWidth).clamp(box.maxWidth, double.infinity),
                      height: height,
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
                      child: Row(children: [
                        ...cells[r]!,
                        const Spacer(),
                        const SizedBox(width: _tailWidth), // as the board: no chevron, the whole row opens the summary
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ]),
  ];
}

/// Search by name or ID, then the chips' filters.
List<StudentReport> filterStudents(List<StudentReport> reports, String query, {required bool toCheck, required bool missing}) => [
      for (final r in byLastName(reports))
        if (matchesStudent(r.student, query) && (!toCheck || needsCheck(r)) && (!missing || isMissing(r))) r
    ];
