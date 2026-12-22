import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'quiz_form.dart' show FieldWithLabel;

/// System text big enough that two things side by side no longer fit on a small phone.
bool largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13;

/// A screen with a big title, an optional line under it, and buttons pinned to the bottom. On a pushed
/// screen the app bar holds only the back button and the actions, and the title sits below it at the gutter.
class TitledPage extends StatelessWidget {
  const TitledPage({super.key, required this.title, this.subtitle, this.subtitleWidget, this.titleBadge, this.actions, required this.body, this.bottom, this.bottomBar});

  final String title;
  final String? subtitle;

  /// Instead of [subtitle], for a line with icons.
  final Widget? subtitleWidget;

  /// Beside the title, such as the BETA tag.
  final Widget? titleBadge;
  final List<Widget>? actions;
  final Widget body;
  final Widget? bottom;

  /// The app's bottom bar, for a pushed screen that keeps it.
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final pushed = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A pushed title sits in the body and wraps whole; a tab's sits in the fixed app bar and is one fixed word.
        switch (titleBadge) {
          null => pushed ? Text(title, style: pageTitle(context.palette.ink)) : Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageTitle(context.palette.ink)),
          // Wrap: on a narrow phone the badge goes under the title instead of cutting it to "Quizz…" (#19)
          final badge => Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              // large text shrinks beside the buttons instead of being cut
              FittedBox(fit: BoxFit.scaleDown, child: Text(title, maxLines: 1, style: pageTitle(context.palette.ink))),
              badge,
            ]),
        },
        if (subtitle != null) Text(subtitle!, style: sheetText(13, color: context.palette.muted)),
        ?subtitleWidget,
      ],
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: pushed ? 48 : (subtitle == null && subtitleWidget == null ? 72 : 88),
        titleSpacing: gutter,
        title: pushed ? null : heading,
        actions: [...?actions, const SizedBox(width: 12)],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pushed) Padding(padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 8), child: heading),
            Expanded(child: body),
            if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 26), child: bottom),
          ],
        ),
      ),
      bottomNavigationBar: bottomBar,
    );
  }
}

/// The small tracked heading above a group of rows.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(gutter, 26, gutter, 8)});
  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Text(text.toUpperCase(),
            semanticsLabel: text,
            style: sheetText(13, weight: FontWeight.w700, color: context.palette.muted).copyWith(letterSpacing: 0.78)),
      );
}

/// Said wherever an average holds a Missed 0.
const missedZeroNote = 'Missed counts as 0. Mark Excused if there was a good reason.';

/// A soft box with an info sign: what a number on the screen means.
class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 10, gutter, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: BoardIcons.info(size: 18, color: p.ink, stroke: 2.2)),
        Expanded(child: Text(text, style: sheetText(14, color: p.ink).copyWith(height: 1.45))),
      ]),
    );
  }
}

/// A short line of text where a list would be, saying what to do next.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  // Aligned, so that as a whole page body the note's area stays the text's size, not down to the next rule.
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 24, gutter, 0),
          child: Text(text, style: sheetText(15, color: context.palette.muted)),
        ),
      );
}

/// Builds from [load], loaded again after every change to the database.
class Live<T> extends ConsumerStatefulWidget {
  const Live({super.key, required this.load, required this.builder});

  final Future<T> Function(AppDb db) load;
  final Widget Function(BuildContext context, T data) builder;

  @override
  ConsumerState<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends ConsumerState<Live<T>> {
  late final Stream<T> _stream = (() {
    final db = ref.read(dbProvider);
    return db.live(() => widget.load(db));
  })();

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) return EmptyNote('Could not load this: ${snap.error}');
          return snap.hasData ? widget.builder(context, snap.data as T) : const SizedBox.shrink();
        },
      );
}

/// A bottom sheet that scrolls when its content does not fit: large text on a small phone.
Future<T?> showPaperSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(child: Column(children: [const SheetHandle(), builder(context)])),
    );

/// The sheet's grab handle: 40×4, 12 above and 14 below.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 14),
        child: Center(
          child: Container(width: 40, height: 4, decoration: BoxDecoration(color: context.palette.outline, borderRadius: BorderRadius.circular(2))),
        ),
      );
}

/// The yellow-edged note that says what a change will do.
class NoteBox extends StatelessWidget {
  const NoteBox(this.text, {super.key, this.size = 14, this.margin = EdgeInsets.zero});
  final String text;
  final double size;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(color: p.note, border: Border(left: BorderSide(color: p.needsYou, width: 3))),
      child: Text(text, style: sheetText(size, weight: FontWeight.w500, color: p.ink)),
    );
  }
}

/// A red-outlined pill for what cannot be undone.
class DangerButton extends StatelessWidget {
  const DangerButton(this.label, {super.key, required this.onPressed, this.icon});
  final String label;
  final VoidCallback onPressed;

  /// Before the words, such as the trash on Delete this class.
  final BoardIcon? icon;

  @override
  Widget build(BuildContext context) {
    final red = context.palette.red;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(foregroundColor: red, side: BorderSide(color: red), minimumSize: const Size(48, 52)),
      onPressed: onPressed,
      child: icon == null
          ? Text(label)
          : Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [icon!(size: 18, color: red), Flexible(child: Text(label))]),
    );
  }
}

/// Asks for one line of text; null if the teacher cancels.
Future<String?> askText(BuildContext context,
    {required String title, required String label, required String action, String initial = ''}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) {
      void done() {
        if (controller.text.trim().isNotEmpty) Navigator.pop(context, controller.text.trim());
      }

      return AlertDialog(
        title: Text(title),
        content: FieldWithLabel(
          label,
          child: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => done(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: done, child: Text(action)),
        ],
      );
    },
  );
}
