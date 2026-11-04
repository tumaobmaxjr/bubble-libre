/// What the screens need from the phone, as providers so tests can swap in fakes.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'data/db.dart';
import 'engine/capture.dart';
import 'engine/engine.dart';
import 'engine/phone/phone_engine.dart';
import 'feedback.dart';

/// The phone's database file.
final dbFileProvider = Provider<Future<File> Function()>(
    (ref) => () async => File('${(await getApplicationDocumentsDirectory()).path}/bubblelibre.sqlite'));

final dbProvider = Provider<AppDb>((ref) {
  final file = ref.read(dbFileProvider);
  final db = AppDb(driftDatabase(
      name: 'bubblelibre', native: DriftNativeOptions(databasePath: () async => (await file()).path)));
  ref.onDispose(db.close);
  return db;
});

/// Light, Dark or System, in pref `theme`. New installs start on Light.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  /// Done when the stored choice is in [state]: the app waits for it, so a Dark phone never flashes Light.
  late Future<void> loaded;

  @override
  ThemeMode build() {
    loaded = ref.watch(dbProvider).getPref('theme').then<void>((v) {
      if (ref.mounted) state = ThemeMode.values.asNameMap()[v] ?? ThemeMode.light;
    }).catchError((Object _) {}); // an unreadable database must still open the app; its screens say what is wrong
    return ThemeMode.light;
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(dbProvider).setPref('theme', mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

final scanFeedbackProvider = Provider<ScanFeedback>((ref) => ScanFeedback(ref.watch(dbProvider)));

final engineProvider = Provider<Engine>((ref) => PhoneEngine());

final captureProvider = Provider<Future<CaptureSource> Function()>((ref) => CameraCaptureSource.open);

/// Opens the phone's print/share menu; true when the teacher printed or shared it.
final printPdfProvider = Provider<Future<bool> Function(Uint8List pdf, String name)>(
    (ref) => (pdf, name) => Printing.layoutPdf(onLayout: (_) async => pdf, name: name));

/// The text of a CSV file the teacher picks, or null if they cancel.
final pickCsvProvider = Provider<Future<String?> Function()>((ref) => () async {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt']);
      if (files.isEmpty) return null;
      return utf8.decode(await files.first.xFile.readAsBytes(), allowMalformed: true);
    });

/// Writes the CSV to one file on the phone and opens the share menu; nothing is sent unless the
/// teacher sends it (ADR-0006).
final shareCsvProvider = Provider<Future<void> Function(String csv, String fileName)>((ref) => (csv, fileName) async =>
    shareCsvFile(csv, fileName,
        dir: await getTemporaryDirectory(),
        share: (path) => SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'text/csv')]))));

final tempDirProvider = Provider<Future<Directory> Function()>((ref) => getTemporaryDirectory);

/// Opens the share menu for a backup file; nothing is sent unless the teacher sends it (ADR-0006).
final shareBackupProvider = Provider<Future<void> Function(String path)>(
    (ref) => (path) => SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'application/vnd.sqlite3')])));

/// The path of a backup file the teacher picks, or null if they cancel.
final pickBackupProvider = Provider<Future<String?> Function()>((ref) => () async {
      // Any file type: phones do not know .sqlite, so a filter would hide the backup.
      final files = await FilePicker.pickFiles(type: FileType.any);
      return files.isEmpty ? null : files.first.path;
    });

/// Replaces the phone's database with the backup at [path], which [AppDb.isBackup] accepted. The old
/// file is kept until the backup has opened and upgraded, so a failure leaves the phone as it was.
final restoreDbProvider = Provider<Future<void> Function(String path)>((ref) => (path) async {
      final live = await ref.read(dbFileProvider)();
      final incoming = File('${live.path}.restoring');
      final old = File('${live.path}.old');
      await File(path).copy(incoming.path);
      await ref.read(dbProvider).close();
      var swapped = false;
      try {
        await live.copy(old.path);
        await incoming.rename(live.path); // atomic: a crash leaves one whole database or the other
        swapped = true;
        ref.invalidate(dbProvider);
        await ref.read(dbProvider).getPref('theme'); // opening it runs the migrations
      } catch (_) {
        if (swapped) {
          await ref.read(dbProvider).close();
          await old.rename(live.path);
        }
        ref.invalidate(dbProvider);
        rethrow;
      } finally {
        for (final f in [incoming, old]) {
          if (await f.exists()) await f.delete();
        }
      }
    });

/// Writes [csv] to [dir] with a UTF-8 BOM (so Excel reads accented names right) and hands it to
/// [share]. The file must outlive share(): the receiving app may read it later. Earlier shared
/// CSVs are deleted first, so at most one copy of results is ever left on the phone.
Future<void> shareCsvFile(String csv, String fileName,
    {required Directory dir, required Future<void> Function(String path) share}) async {
  final shared = Directory('${dir.path}/shared-csv');
  if (await shared.exists()) await shared.delete(recursive: true);
  await shared.create(recursive: true);
  final file = File('${shared.path}/$fileName');
  await file.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);
  await share(file.path);
}
