import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../theme.dart';

/// A screen with a big title, an optional line under it, and buttons pinned to the bottom.
class TitledPage extends StatelessWidget {
  const TitledPage({super.key, required this.title, this.subtitle, this.actions, required this.body, this.bottom});

  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget body;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: subtitle == null ? 72 : 88,
        titleSpacing: Navigator.canPop(context) ? 0 : 18,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sheetText(30, weight: FontWeight.w800, color: context.palette.ink).copyWith(letterSpacing: -0.3)),
            if (subtitle != null) Text(subtitle!, style: sheetText(13, color: context.palette.muted)),
          ],
        ),
        actions: [...?actions, const SizedBox(width: 6)],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: body),
            if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: bottom),
          ],
        ),
      ),
    );
  }
}

/// The small tracked heading above a group of rows.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(18, 26, 18, 8)});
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

/// A short line of text where a list would be, saying what to do next.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  // Aligned, so that as a whole page body the note's area stays the text's size, not down to the next rule.
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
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
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: done, child: Text(action)),
        ],
      );
    },
  );
}
