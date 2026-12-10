/// The rules for automatic backups to a folder: file names and which old backups to delete.
library;

const gradebookFolderFileName = 'Gradebook.xlsx';

String backupFileName(DateTime day) =>
    'BubbleLibre backup ${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}.xlsx';

final _dated = RegExp(r'^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx$');
final _partial = RegExp(r'^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx\.partial$');

/// Our dated backups past the newest [keep], and our leftover .partial files; no other name.
List<String> backupsToDelete(List<String> names, {int keep = 10}) {
  final dated = names.where(_dated.hasMatch).toList()..sort(); // ISO dates sort as text
  return [...dated.take((dated.length - keep).clamp(0, dated.length)), ...names.where(_partial.hasMatch)];
}
