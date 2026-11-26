import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// The file picker answering with a CSV file, or cancelled when [csv] is null.
Override pickedCsv(String? csv) =>
    pickListProvider.overrideWithValue(() async => csv == null ? null : (name: 'list.csv', bytes: Uint8List.fromList(utf8.encode(csv))));

/// The file picker answering with these bytes.
Override pickedFile(String name, Uint8List bytes) => pickListProvider.overrideWithValue(() async => (name: name, bytes: bytes));

/// On the guide: choose the file and wait for the check screen (a workbook is read on another thread).
Future<void> chooseFile(WidgetTester tester) async {
  await tester.tap(find.text('Choose Excel file'));
  await settle(tester);
}

/// On the guide: choose the file, then tap the "Add N students" button.
Future<void> chooseAndAdd(WidgetTester tester) async {
  await chooseFile(tester);
  await tester.tap(find.textContaining(RegExp(r'^Add \d+ students?$')));
  await settle(tester);
}

/// Edit class for [classListId]: where students are added, imported and removed.
Future<Widget> editingClass(WidgetTester tester, AppDb db, int classListId) async =>
    NewClassScreen(editing: (await tester.runAsync(() => db.getClassList(classListId)))!);
