import 'dart:io';

import 'package:bubblelibre/data/backup_folder.dart';
import 'package:flutter/services.dart';

/// An in-memory folder: [files] by sub ('' or 'Backups'), then by name.
class FakeBackupFolder extends BackupFolder {
  FakeBackupFolder();

  final files = <String, Map<String, List<int>>>{};
  bool lost = false;
  bool ioError = false;
  ({String uri, String name})? pickResult;
  Object? pickThrows;
  final released = <String>[];
  final copyOuts = <({String uri, String sub, String name, String dest})>[];

  void _check() {
    if (lost) throw const FolderLost();
    if (ioError) throw PlatformException(code: 'io');
  }

  @override
  Future<({String uri, String name})?> pick() async {
    if (pickThrows != null) throw pickThrows!;
    return pickResult;
  }

  @override
  Future<void> release(String uri) async => released.add(uri);

  @override
  Future<void> write(String uri, String sub, String name, String srcPath) async {
    _check();
    (files[sub] ??= {})[name] = await File(srcPath).readAsBytes();
  }

  @override
  Future<List<String>> list(String uri, String sub) async {
    _check();
    return [...?files[sub]?.keys];
  }

  @override
  Future<void> delete(String uri, String sub, String name) async {
    _check();
    files[sub]?.remove(name);
  }

  @override
  Future<void> copyOut(String uri, String sub, String name, String destPath) async {
    _check();
    copyOuts.add((uri: uri, sub: sub, name: name, dest: destPath));
    await File(destPath).writeAsBytes(files[sub]![name]!);
  }
}
