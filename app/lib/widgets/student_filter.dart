import 'package:flutter/material.dart';

import '../data/quiz_data.dart' show ListOrder;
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

/// Which words a [SortHeading] says: A to Z, lowest score first, a quiz column's, newest first (`down`) or soonest first.
enum SortKind { name, score, quiz, changed, date }

/// A heading that sorts: tapping it sorts by it, tapping it again reverses. After its text [builder] gets an arrow: `ink`
/// and up or down when the list is [sorted] by it, a faint up-down one when not. With [onTap] null (scores hidden) it is
/// plain text, no button and no arrow. At least 48 × 48.
class SortHeading extends StatelessWidget {
  const SortHeading({
    super.key,
    required this.name,
    required this.kind,
    required this.sorted,
    required this.down,
    required this.onTap,
    required this.builder,
    this.alignment = Alignment.centerLeft,
  });

  /// What a screen reader calls it: `Student`, `Score`, a quiz's full name.
  final String name;
  final SortKind kind;
  final bool sorted, down;
  final VoidCallback? onTap;
  final Alignment alignment;

  /// Lays out the text in the given style, then the arrow (null when the heading does not sort).
  final Widget Function(TextStyle style, Widget? arrow) builder;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = sheetText(12, weight: sorted ? FontWeight.w800 : FontWeight.w700, color: sorted ? p.ink : p.muted);
    if (onTap == null) return Semantics(label: name, excludeSemantics: true, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Align(alignment: alignment, child: builder(style, null))));
    final (low, high) = switch (kind) {
      SortKind.name => ('A to Z', 'Z to A'),
      SortKind.score => ('lowest first', 'highest first'),
      SortKind.quiz => ('lowest score first', 'highest score first'),
      SortKind.changed => ('newest first', 'oldest first'),
      SortKind.date => ('soonest first', 'latest first'),
    };
    // Changed is the one list whose first tap points down (newest first): its words run the other way round
    final shownHigh = kind == SortKind.changed ? !down : down;
    final label = !sorted ? name : '$name, sorted ${shownHigh ? high : low}';
    final hint = sorted && !shownHigh
        ? 'sort ${kind == SortKind.quiz ? 'highest first' : high}'
        : sorted
            ? 'sort ${kind == SortKind.quiz ? 'lowest first' : low}'
            : kind == SortKind.quiz ? 'sort by score, lowest first' : 'sort $low'; // what the first tap does
    final arrow = Padding(
      padding: const EdgeInsets.only(left: 3),
      child: sorted
          ? (down ? BoardIcons.arrowDown : BoardIcons.arrowUp)(size: 14, color: p.ink, stroke: 2.6)
          : BoardIcons.arrowUpDown(size: 14, color: p.muted, stroke: 2.2),
    );
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      onTapHint: hint,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48, minWidth: 48), child: Align(alignment: alignment, child: builder(style, arrow))),
      ),
    );
  }
}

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

/// "Sort" and its headings in one row, for a list with no columns: Classes and Home. 48 high, and it wraps at big text.
class SortStrip extends StatelessWidget {
  const SortStrip({super.key, required this.headings});
  final List<SortHeading> headings;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      // a group: the word is its own node, so the contrast check reads the word and not the whole row
      container: true,
      explicitChildNodes: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(gutter, 0, 12, 0),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.outline))),
        child: Wrap(spacing: 16, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Center(widthFactor: 1, child: Text('Sort', style: sheetText(12, weight: FontWeight.w700, color: p.muted)))),
          for (final h in headings) IntrinsicWidth(child: h), // a heading is as wide as its words, so they share a row
        ]),
      ),
    );
  }
}

/// The strip of Classes (Changed, Name) and Home (Changed, Name, Date). A tap sorts by a heading, its first tap going
/// newest first for Changed and A to Z / soonest first for the others; a 2nd tap reverses.
Widget listSortStrip({
  required List<ListOrder> orders,
  required ListOrder order,
  required bool down,
  required void Function(ListOrder order, bool down) onChange,
}) {
  return SortStrip(headings: [
    for (final o in orders)
      SortHeading(
        name: switch (o) { ListOrder.changed => 'Changed', ListOrder.name => 'Name', ListOrder.date => 'Date' },
        kind: switch (o) { ListOrder.changed => SortKind.changed, ListOrder.name => SortKind.name, ListOrder.date => SortKind.date },
        sorted: o == order,
        down: down,
        onTap: () => onChange(o, o == order ? !down : o == ListOrder.changed),
        builder: (style, arrow) => Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          // the sorted heading is underlined, as the board draws it
          decoration: o == order ? BoxDecoration(border: Border(bottom: BorderSide(color: style.color!, width: 2))) : null,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(switch (o) { ListOrder.changed => 'Changed', ListOrder.name => 'Name', ListOrder.date => 'Date' }, style: style),
            ?arrow,
          ]),
        ),
      ),
  ]);
}
