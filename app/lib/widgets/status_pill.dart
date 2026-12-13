import 'package:flutter/material.dart';

import '../theme.dart';
import 'board_icons.dart';
import 'dashed_border.dart';

/// An outlined status pill: 26 high, stadium, 12/800. [icon] is drawn at 14. [strong] is the darker
/// border of Moved here and Removed; [muted] greys the words (Not started, Not printed).
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.icon, this.strong = false, this.muted = false, this.color});

  final String label;
  final BoardIcon? icon;
  final bool strong, muted;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = color ?? (muted ? p.muted : p.ink);
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: strong ? p.muted : (color ?? p.outline)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
        if (icon != null) icon!(size: 14, color: c),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(12, weight: FontWeight.w800, color: c))),
      ]),
    );
  }
}

/// The yellow "to check" pill: a flag and [text] (the count when null). The one place yellow is a surface.
/// [big] is the Home card's: 28 high, 13/800.
class ToCheckPill extends StatelessWidget {
  const ToCheckPill(this.n, {super.key, this.text, this.big = false});

  final int n;
  final String? text;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: BoxConstraints(minHeight: big ? 28 : 26),
      padding: EdgeInsets.symmetric(horizontal: big ? 10 : 9),
      decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
        BoardIcons.flag(size: 14, color: p.onNeedsYou),
        Flexible(child: Text(text ?? '$n', maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(big ? 13 : 12, weight: FontWeight.w800, color: p.onNeedsYou))),
      ]),
    );
  }
}

/// The 30×26 yellow tile that marks a table cell to check.
class ToCheckTile extends StatelessWidget {
  const ToCheckTile({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'To check',
      excludeSemantics: true,
      child: Container(
        width: 30,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(7)),
        child: BoardIcons.flag(size: 15, color: p.onNeedsYou),
      ),
    );
  }
}

/// Where a student or a quiz stands.
enum Status { passed, below, missed, excused, exempt, toCheck, done, notOnList, notScanned }

/// A status pill: 26 high, stadium, 12/800, always with its word. Tinted fills, except Done, Not on the list yet
/// (dashed) and Not scanned, which are outlined. [text] replaces the word, such as "Not started" or "1 to check".
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.text});

  final Status status;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (String word, Color fg, Color? fill, Color? border, BoardIcon? icon) = switch (status) {
      Status.passed => ('Passed', p.passed, p.passedSoft, null, BoardIcons.check(stroke: 2.4)),
      Status.below => ('Below', p.red, p.dangerSoft, null, null),
      Status.missed => ('Missed', p.missed, p.missedSoft, null, null),
      Status.excused => ('Excused', p.excused, p.excusedSoft, null, null),
      Status.exempt => ('Exempt', p.muted, p.exemptSoft, null, null),
      Status.toCheck => ('To check', p.onNeedsYou, p.needsYou, null, BoardIcons.flag),
      Status.done => ('Done', p.passed, null, p.passed, BoardIcons.check(stroke: 2.6)),
      Status.notOnList => ('Not on the list yet', p.muted, null, p.outline, BoardIcons.dash),
      Status.notScanned => ('Not scanned', p.muted, null, p.outline, BoardIcons.clock),
    };
    final dashed = status == Status.notOnList;
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
        border: border == null || dashed ? null : Border.all(color: border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
        if (icon != null) icon(size: 14, color: fg),
        Flexible(child: Text(text ?? word, maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(12, weight: FontWeight.w800, color: fg))),
      ]),
    );
    return dashed ? CustomPaint(foregroundPainter: DashedBorder(border!, radius: 999), child: pill) : pill;
  }
}

/// A pencil and the word Typed, with the reason small after it: what marks a result the teacher typed, never colour alone.
/// [compact] is the pencil only, for the 60-wide cell, and [reason] is the label of the stored reason, if any.
class TypedTag extends StatelessWidget {
  const TypedTag({super.key, this.reason, this.compact = false});

  final String? reason;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'typed${reason == null ? '' : ', $reason'}',
      excludeSemantics: true,
      child: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.end, children: [
        BoardIcons.pencil(size: compact ? 12 : 13, color: p.muted, stroke: 2.2),
        if (!compact) Text('Typed', style: sheetText(12, weight: FontWeight.w800, color: p.muted)),
        if (!compact && reason != null) Text(reason!, style: sheetText(11, color: p.muted)),
      ]),
    );
  }
}

String markLabel(String mark) => mark == 'excused' ? 'Excused' : 'Exempt';

/// The status of a mark, 'excused' or 'exempt'.
Status markStatus(String mark) => mark == 'excused' ? Status.excused : Status.exempt;

/// "N tries" with the copy glyph: muted, no colour of its own. [compact] is glyph and number only, for the 60-wide cell.
/// With [onTap] it is a 48 high button that opens the tries list; without, the row it sits in does the tapping.
class TriesMark extends StatelessWidget {
  const TriesMark(this.n, {super.key, this.compact = false, this.size = 12, this.onTap});

  final int n;
  final bool compact;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mark = Row(mainAxisSize: MainAxisSize.min, spacing: compact ? 2 : 4, children: [
      BoardIcons.copy(size: compact ? 11 : size + 1, color: p.muted, stroke: 2.2),
      Text(compact ? '$n' : '$n tries', style: sheetText(compact ? 11 : size, weight: FontWeight.w700, color: p.muted)),
    ]);
    if (onTap == null) return ExcludeSemantics(child: mark);
    return Semantics(
      button: true,
      label: '$n tries',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48, minWidth: 48), child: Center(widthFactor: 1, child: mark)),
      ),
    );
  }
}
