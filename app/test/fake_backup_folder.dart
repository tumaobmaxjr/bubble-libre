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
  /// What [describe] answers, or throws.
  ({String where, bool cloud}) described = (where: 'Phone storage › Documents › BubbleLibre', cloud: false);
  Object? describeThrows;
  bool renameFails = false;
  // stat's modified time: bumped on every write, so a changed file reads as changed.
  final _modified = <String, int>{};
  var _clock = 1000;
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
    _modified['$sub/$name'] = ++_clock;
  }

  /// A teacher editing a file in another app.
  void edit(String sub, String name, List<int> bytes) {
    files[sub]![name] = bytes;
    _modified['$sub/$name'] = ++_clock;
  }

  @override
  Future<({String where, bool cloud})> describe(String uri) async {
    if (describeThrows != null) throw describeThrows!;
    return described;
  }

  @override
  Future<({int size, int modified})?> stat(String uri, String sub, String name) async {
    _check();
    final b = files[sub]?[name];
    return b == null ? null : (size: b.length, modified: _modified['$sub/$name'] ?? 0);
  }

  @override
  Future<void> rename(String uri, String sub, String from, String to) async {
    _check();
    if (renameFails) throw PlatformException(code: 'io');
    files[sub]![to] = files[sub]!.remove(from)!;
    _modified['$sub/$to'] = _modified.remove('$sub/$from') ?? 0;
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
