/// What the screens need from the phone, as providers so tests can swap in fakes.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'data/db.dart';
import 'engine/capture.dart';
import 'engine/engine.dart';
import 'engine/stub_engine.dart';

final dbProvider = Provider<AppDb>((ref) {
  final db = AppDb(driftDatabase(name: 'bubblelibre'));
  ref.onDispose(db.close);
  return db;
});

// shortcut: no phone engine yet, so every scan is refused with this message; the phone engine plan replaces it.
final engineProvider = Provider<Engine>((ref) => StubEngine(const []));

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
final shareCsvProvider = Provider<Future<void> Function(String csv, String fileName)>((ref) => (csv, fileName) async {
      final file = File('${(await getTemporaryDirectory()).path}/$fileName');
      await file.writeAsString(csv);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/csv')]));
    });
