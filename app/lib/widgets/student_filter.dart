import 'package:flutter/material.dart';

import '../data/class_dashboard.dart';
import '../screens/class_dashboard/parts.dart' show DashChip;
import '../theme.dart';
import 'board_icons.dart';
import 'page.dart';
import 'search_field.dart';

/// Search and Show scores, both 48 high.
class SearchScoresRow extends StatelessWidget {
  const SearchScoresRow({super.key, this.search, required this.onSearch, required this.scores, required this.onScores});

  final TextEditingController? search;
  final ValueChanged<String> onSearch;
  final bool scores;
  final VoidCallback onScores;

  @override
  Widget build(BuildContext context) => Row(spacing: 8, children: [
        Expanded(child: SearchField(hint: 'Name or ID', label: 'Find a student by name or ID', height: 48, controller: search, onChanged: onSearch)),
        DashChip(scores ? 'Hide scores' : 'Show scores', selected: scores, padding: 14, height: 48, onTap: onScores),
      ]);
}

/// Which students a list shows. One at a time.
enum StudentFilter { all, toCheck, missing }

/// What a list with nothing to show says. [all] is for the unfiltered list.
String emptyFilterNote(StudentFilter filter, {required bool searched, required String all}) => searched
    ? 'No student matches.'
    : switch (filter) { StudentFilter.toCheck => 'Nothing to check.', StudentFilter.missing => 'Everyone is scanned.', StudentFilter.all => all };

/// All · To check · Missing, each with its count. To check's count is the yellow badge while anything waits.
class StudentFilterTrack extends StatelessWidget {
  const StudentFilterTrack({super.key, required this.all, required this.toCheck, required this.missing, required this.selected, required this.onChanged});

  final int all, toCheck, missing;
  final StudentFilter selected;
  final ValueChanged<StudentFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget segment(StudentFilter filter, String label, int n, String say, int share) {
      final on = filter == selected;
      final color = on ? p.paper : p.ink;
      final style = sheetText(14, weight: FontWeight.w700, color: color);
      final badge = filter == StudentFilter.toCheck && n > 0;
      return Expanded(
        // with big text each takes room for its longest word, so none is cut in two
        flex: largeText(context) ? share : 1,
        child: Semantics(
          button: true,
          inMutuallyExclusiveGroup: true,
          selected: on,
          label: '$say, $n',
          onTap: () => onChanged(filter),
          excludeSemantics: true,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => onChanged(filter),
            // 48 to tap, drawn 4 inside the track
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              margin: const EdgeInsets.symmetric(vertical: 4),
              alignment: Alignment.center,
              decoration: ShapeDecoration(color: on ? p.ink : null, shape: const StadiumBorder()),
              child: Text.rich(
                TextSpan(text: '$label ', children: [
                  badge
                      ? WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(999)),
                            child: Text('$n', textAlign: TextAlign.center, style: sheetText(12, weight: FontWeight.w800, color: p.onNeedsYou)),
                          ),
                        )
                      : TextSpan(text: '$n', style: sheetText(14, weight: FontWeight.w800, color: on ? p.paper : p.muted)),
                ]),
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(999)),
      // as tall as the tallest, when big text wraps a label onto two lines
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
          segment(StudentFilter.all, 'All', all, 'Show all students', 3),
          segment(StudentFilter.toCheck, 'To check', toCheck, 'Show only sheets to check', 4),
          segment(StudentFilter.missing, 'Missing', missing, 'Show only students with no sheet', 5),
        ]),
      ),
    );
  }
}

/// The Student column's header: says how the list is sorted, and opens the sort sheet. 48 high.
class SortHeader extends StatelessWidget {
  const SortHeader(this.sort, {super.key, required this.onTap});

  final StudentSort sort;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final by = switch (sort) {
      StudentSort.lastName => 'last name',
      StudentSort.firstName => 'first name',
      StudentSort.id => 'ID',
      StudentSort.score => 'score',
    };
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Row(spacing: 3, children: [
            Flexible(child: Text('Student, by $by', maxLines: 2, overflow: TextOverflow.ellipsis, style: sheetText(12, weight: FontWeight.w700, color: p.ink))),
            BoardIcons.chevronDown(size: 14, color: p.ink, stroke: 2.4),
          ]),
        ),
      ),
    );
  }
}

/// The `Sort students` sheet. [names] are the class's, for the examples. Returns the pick, or null when dismissed.
Future<StudentSort?> showSortSheet(BuildContext context, {required StudentSort current, required List<String> names, bool score = false}) =>
    showPaperSheet<StudentSort>(context, (context) {
      final p = context.palette;
      String? firstFour(StudentSort sort, String Function(String) part) {
        final four = sortStudents(names, sort, (n) => (name: n, id: '', score: null)).take(4);
        return four.isEmpty ? null : four.map(part).join(', ');
      }

      Widget option(StudentSort sort, String title, String? note) {
        final on = sort == current;
        return Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          child: InkWell(
            onTap: () => Navigator.pop(context, sort),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
              child: Row(spacing: 12, children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? p.ink : p.muted, width: 2)),
                  child: on ? Container(width: 10, height: 10, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)) : null,
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                    if (note != null) Text(note, style: sheetText(12, color: p.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Semantics(header: true, child: Text('Sort students', style: sheetTitle(p.ink)))),
          option(StudentSort.lastName, 'Last name', firstFour(StudentSort.lastName, surname)),
          option(StudentSort.firstName, 'First name', firstFour(StudentSort.firstName, givenName)),
          option(StudentSort.id, 'Student ID', 'Lowest first'),
          if (score) option(StudentSort.score, 'Score', 'Lowest first, on this quiz'),
        ]),
      );
    });

/// Under a filtered or searched list: how many of the class show, and the way back to everyone.
class FilterCount extends StatelessWidget {
  const FilterCount({super.key, required this.shown, required this.total, required this.searched, required this.onShowAll});

  final int shown, total;
  final bool searched;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 4),
      child: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$shown of $total ${total == 1 ? 'student' : 'students'}${searched ? ' match' : ''}', style: sheetText(13, color: p.muted)),
        TextButton(
          style: TextButton.styleFrom(textStyle: sheetText(13, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
          onPressed: onShowAll,
          child: const Text('Show all'),
        ),
      ]),
    );
  }
}
