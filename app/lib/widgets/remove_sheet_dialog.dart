import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/quiz_data.dart' show SheetView;
import '../data/tries.dart';
import '../theme.dart';

/// "Remove this sheet?" for both screens that can remove one. [otherTries] are the student's other sheets on the quiz
/// and its retake quizzes: they stay. True means Remove; false or null (a tap outside) changes nothing.
Future<bool?> confirmRemoveSheet(BuildContext context, {required int otherTries}) => showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this sheet?'),
        content: Text('Its answers and photo are deleted. Scan it again to bring it back.'
            '${otherTries == 1 ? ' The other try stays.' : otherTries > 1 ? ' The other $otherTries tries stay.' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.palette.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

/// Confirms, deletes and says so on the root messenger, which outlives a screen that pops. The student's other tries
/// are counted on [quizId] and its retake quizzes. False: nothing was removed (cancelled, or a read or the delete failed
/// and said so). Never silent.
Future<bool> removeSheet(BuildContext context, AppDb db, SheetView s, {required int quizId}) async {
  final messenger = ScaffoldMessenger.of(context);
  const failed = SnackBar(content: Text("Couldn't remove the sheet. Try again."));
  final int others;
  try {
    final student = s.student;
    others = student == null ? 0 : (await sheetsOfStudent(db, quizId, student.id)).where((r) => r.id != s.row.id).length;
  } catch (_) {
    messenger.showSnackBar(failed);
    return false;
  }
  if (!context.mounted || await confirmRemoveSheet(context, otherTries: others) != true) return false;
  try {
    await db.deleteSheet(s.row.id);
  } catch (_) {
    messenger.showSnackBar(failed);
    return false;
  }
  messenger.showSnackBar(const SnackBar(content: Text('Sheet removed.')));
  return true;
}
