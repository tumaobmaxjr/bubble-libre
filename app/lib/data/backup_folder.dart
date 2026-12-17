/// The folder the teacher picked once (Android's folder picker); files are written into it, listed, deleted and copied out.
library;

import 'package:flutter/services.dart';

/// The picked folder is gone, or the app lost its permission to it.
class FolderLost implements Exception {
  const FolderLost();
}

class BackupFolder {
  const BackupFolder([this.channel = const MethodChannel('bubblelibre/folder')]);

  final MethodChannel channel;

  /// Null when the teacher cancels.
  Future<({String uri, String name})?> pick() async {
    final r = await _call<Map<Object?, Object?>>('pick', null);
    return r == null ? null : (uri: r['uri']! as String, name: r['name']! as String);
  }

  /// Gives up the app's permission to a folder it no longer uses; errors are ignored.
  Future<void> release(String uri) async {
    try {
      await channel.invokeMethod<void>('release', {'uri': uri});
    } catch (_) {}
  }

  /// [sub] is '' for the BubbleLibre folder itself, or 'Backups'.
  Future<void> write(String uri, String sub, String name, String srcPath) =>
      _call<void>('write', {'uri': uri, 'sub': sub, 'name': name, 'src': srcPath});

  Future<List<String>> list(String uri, String sub) async =>
      (await _call<List<Object?>>('list', {'uri': uri, 'sub': sub, 'name': ''}) ?? const []).cast<String>();

  /// The files of [list], each with when it was last saved; null when the folder doesn't say.
  Future<Map<String, DateTime?>> listTimes(String uri, String sub) async => {
        for (final MapEntry(:key, :value) in (await _call<Map<Object?, Object?>>('listTimes', {'uri': uri, 'sub': sub, 'name': ''}) ?? const {}).entries)
          key! as String: value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int),
      };

  Future<void> delete(String uri, String sub, String name) => _call<void>('delete', {'uri': uri, 'sub': sub, 'name': name});

  Future<void> copyOut(String uri, String sub, String name, String destPath) =>
      _call<void>('copyOut', {'uri': uri, 'sub': sub, 'name': name, 'dest': destPath});

  /// Where the folder is, for the Settings row: 'Phone storage › Documents › BubbleLibre' or 'Google Drive › BubbleLibre'.
  Future<({String where, bool cloud})> describe(String uri) async {
    final r = (await _call<Map<Object?, Object?>>('describe', {'uri': uri}))!;
    return (where: r['where']! as String, cloud: r['cloud']! as bool);
  }

  /// Shows the BubbleLibre folder in the files app: 'folder', 'app' (only the provider's own app opened) or 'none'.
  Future<String> open(String uri) async => (await _call<String>('open', {'uri': uri}))!;

  Future<void> rename(String uri, String sub, String from, String to) => _call<void>('rename', {'uri': uri, 'sub': sub, 'name': from, 'to': to});

  Future<T?> _call<T>(String method, Object? args) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      if (e.code == 'lost') throw const FolderLost();
      rethrow;
    }
  }
}
