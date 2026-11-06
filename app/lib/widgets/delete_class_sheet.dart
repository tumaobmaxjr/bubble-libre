import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/report.dart';
import '../screens/results_screen.dart';
import '../theme.dart';
import 'page.dart';

/// Asks before deleting the class. [context] stays open under the sheet for Export.
Future<void> showDeleteClassSheet(BuildContext context, int classListId) => showPaperSheet(
      context,
      (_) => DeleteClassSheet(classListId: classListId, onExport: (quizzes) => _openResults(context, quizzes, classListId)),
    );

/// Results export one quiz at a time: opens the only quiz with sheets, or asks which of [quizzes].
Future<void> _openResults(BuildContext context, List<Quiz> quizzes, int classListId) async {
  final nav = Navigator.of(context);
  final quizId = quizzes.length == 1
      ? quizzes.single.id
      : await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Export which quiz?'),
            children: [
              for (final q in quizzes)
                SimpleDialogOption(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  onPressed: () => Navigator.pop(context, q.id),
                  child: Text(q.name),
                ),
            ],
          ),
        );
  if (quizId != null) {
    nav.push(MaterialPageRoute(builder: (_) => ResultsScreen(quizId: quizId, classListId: classListId)));
  }
}

class DeleteClassSheet extends ConsumerStatefulWidget {
  const DeleteClassSheet({super.key, required this.classListId, required this.onExport});

  final int classListId;
  final void Function(List<Quiz> quizzes) onExport;

  @override
  ConsumerState<DeleteClassSheet> createState() => _DeleteClassSheetState();
}

class _DeleteClassSheetState extends ConsumerState<DeleteClassSheet> {
  var _deleting = false;

  Future<void> _delete() async {
    if (_deleting) return; // a double tap would pop the screen under the sheet
    _deleting = true;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dbProvider).deleteClassList(widget.classListId);
      nav.popUntil((route) => route.isFirst);
    } catch (_) {
      _deleting = false;
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete the class. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) => classImpact(db, widget.classListId),
      builder: (context, i) {
        if (i == null) return const SizedBox.shrink(); // just deleted, the sheet is closing
        final p = context.palette;
        final n = i.sheets;

        Widget count(String label, String value) => Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
              child: Row(spacing: 12, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: sheetText(15, color: p.muted)),
                Expanded(
                  child: Text(value, textAlign: TextAlign.right, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                ),
              ]),
            );

        return Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(spacing: 10, children: [
              Icon(Icons.error_outline, size: 22, color: p.red),
              Expanded(child: Text('Delete ${i.name}?', style: sheetTitle(p.ink))),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 14),
              child: Text('This cannot be undone. Deleting the class also deletes everything scanned for it.', style: sheetText(16, color: p.ink)),
            ),
            Divider(height: 1, thickness: 1, color: p.hairline),
            count('Students on the list', '${i.students}'),
            count('Scanned sheets', '$n'),
            count('Quizzes affected', i.quizzes.isEmpty ? 'None' : i.quizzes.map((q) => q.name).join(', ')),
            if (n > 0) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${n == 1 ? 'Its 1 sheet is' : 'Its $n sheets are'} removed from ${joinNames([for (final q in i.scanned) q.name])}. '
                  '${i.scanned.length == 1 ? 'The quiz stays.' : 'The quizzes stay.'}',
                  style: sheetText(14, color: p.ink),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 14),
                child: Text('Scores and sheet photos go too. Export the results first if you might need them later.',
                    style: sheetText(14, color: p.muted)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onExport(i.scanned);
                },
                child: const Text('Export results first'),
              ),
            ],
            const SizedBox(height: 10),
            FilledButton(
                style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                onPressed: () => Navigator.pop(context),
                child: const Text('Keep this class')),
            const SizedBox(height: 8),
            DangerButton(n == 0 ? 'Delete class' : 'Delete class and ${plural(n, 'sheet')}', onPressed: _delete),
          ]),
        );
      },
    );
  }
}
