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
  int describeCalls = 0;
  bool renameFails = false;
  bool copyOutFails = false;
  /// A second folder with its own files and failures, for the uri it is filed under (the cloud place in tests).
  final others = <String, FakeBackupFolder>{};
  final copyOuts = <({String uri, String sub, String name, String dest})>[];
  /// Runs as a write starts, before the file is touched; may throw to stop it.
  Future<void> Function(String sub, String name)? onWrite;
  bool listFails = false;
  /// When a file was last saved, by name; null when the folder doesn't say.
  final times = <String, DateTime>{};
  /// Names of the files written, in order.
  final writes = <String>[];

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
  Future<void> release(String uri) async => others[uri] != null ? others[uri]!.release(uri) : released.add(uri);

  @override
  Future<void> write(String uri, String sub, String name, String srcPath) async {
    if (others[uri] case final o?) return o.write(uri, sub, name, srcPath);
    _check();
    await onWrite?.call(sub, name);
    writes.add(name);
    (files[sub] ??= {})[name] = await File(srcPath).readAsBytes();
  }

  /// A teacher editing a file in another app.
  void edit(String sub, String name, List<int> bytes) {
    files[sub]![name] = bytes;
  }

  @override
  Future<({String where, bool cloud})> describe(String uri) async {
    describeCalls++;
    if (others[uri] case final o?) return o.describe(uri);
    if (describeThrows != null) throw describeThrows!;
    return described;
  }

  /// What [open] answers; the uris it was asked to open are in [opened].
  String openResult = 'folder';
  final opened = <String>[];

  @override
  Future<String> open(String uri) async {
    if (others[uri] case final o?) return o.open(uri);
    _check();
    opened.add(uri);
    return openResult;
  }

  @override
  Future<void> rename(String uri, String sub, String from, String to) async {
    if (others[uri] case final o?) return o.rename(uri, sub, from, to);
    _check();
    if (renameFails) throw PlatformException(code: 'io');
    files[sub]![to] = files[sub]!.remove(from)!;
  }

  @override
  Future<List<String>> list(String uri, String sub) async {
    if (others[uri] case final o?) return o.list(uri, sub);
    _check();
    if (listFails) throw PlatformException(code: 'io');
    return [...?files[sub]?.keys];
  }

  @override
  Future<Map<String, DateTime?>> listTimes(String uri, String sub) async {
    if (others[uri] case final o?) return o.listTimes(uri, sub);
    return {for (final n in await list(uri, sub)) n: times[n]};
  }

  @override
  Future<void> delete(String uri, String sub, String name) async {
    if (others[uri] case final o?) return o.delete(uri, sub, name);
    _check();
    files[sub]?.remove(name);
  }

  @override
  Future<void> copyOut(String uri, String sub, String name, String destPath) async {
    if (others[uri] case final o?) return o.copyOut(uri, sub, name, destPath);
    _check();
    if (copyOutFails) throw PlatformException(code: 'io');
    copyOuts.add((uri: uri, sub: sub, name: name, dest: destPath));
    await File(destPath).writeAsBytes(files[sub]![name]!);
  }
}
