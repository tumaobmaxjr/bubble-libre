import 'package:bubblelibre/data/auto_backup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backupFileName', () {
    expect(backupFileName(DateTime(2026, 1, 5)), 'BubbleLibre backup 2026-01-05.xlsx');
    expect(gradebookFolderFileName, 'Gradebook.xlsx');
  });

  test('backupsToDelete: the dated names past the newest 10, and our .partial ones', () {
    final dated = [for (var d = 1; d <= 12; d++) backupFileName(DateTime(2026, 12, d))];
    const other = ['notes.xlsx', 'BubbleLibre backup copy.xlsx'];
    const partial = 'BubbleLibre backup 2026-12-01.xlsx.partial';
    final names = [...dated.reversed.take(6), ...other, partial, ...dated.take(6)]; // not in date order
    expect(backupsToDelete(names).toSet(), {dated[0], dated[1], partial});
    expect(backupsToDelete(dated.take(10).toList()), isEmpty);
  });
}
