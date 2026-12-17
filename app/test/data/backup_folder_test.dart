import 'package:bubblelibre/data/backup_folder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('bubblelibre/folder');
  void mock(Future<Object?>? Function(MethodCall) h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, h);
  tearDown(() => mock((_) async => null));

  test('write sends the four arguments', () async {
    MethodCall? seen;
    mock((c) async {
      seen = c;
      return null;
    });
    await const BackupFolder().write('content://t', 'Backups', 'a.xlsx', '/tmp/a');
    expect(seen!.method, 'write');
    expect(seen!.arguments, {'uri': 'content://t', 'sub': 'Backups', 'name': 'a.xlsx', 'src': '/tmp/a'});
  });

  test('a lost folder becomes FolderLost', () async {
    mock((_) async => throw PlatformException(code: 'lost'));
    expect(const BackupFolder().write('u', '', 'a', '/x'), throwsA(isA<FolderLost>()));
  });

  test('an ordinary file error stays a PlatformException', () async {
    mock((_) async => throw PlatformException(code: 'io'));
    expect(const BackupFolder().write('u', '', 'a', '/x'), throwsA(isA<PlatformException>()));
  });

  test('pick returns null when cancelled, and uri and name otherwise', () async {
    mock((_) async => null);
    expect(await const BackupFolder().pick(), isNull);
    mock((_) async => {'uri': 'content://t', 'name': 'Drive'});
    expect(await const BackupFolder().pick(), (uri: 'content://t', name: 'Drive'));
  });

  test('list, delete and copyOut use the channel', () async {
    final calls = <MethodCall>[];
    mock((c) async {
      calls.add(c);
      return c.method == 'list' ? ['a', 'b'] : null;
    });
    const f = BackupFolder();
    expect(await f.list('u', 'Backups'), ['a', 'b']);
    await f.delete('u', 'Backups', 'a');
    await f.copyOut('u', '', 'g.xlsx', '/d');
    expect(calls.map((c) => c.method), ['list', 'delete', 'copyOut']);
    expect(calls[2].arguments, {'uri': 'u', 'sub': '', 'name': 'g.xlsx', 'dest': '/d'});
  });

  test('listTimes gives each file and when it was saved, if the folder says', () async {
    final at = DateTime(2026, 12, 17, 13, 16);
    late MethodCall call;
    mock((c) async {
      call = c;
      return {'a': at.millisecondsSinceEpoch, 'b': null};
    });
    expect(await const BackupFolder().listTimes('u', 'Backups'), {'a': at, 'b': null});
    expect(call.method, 'listTimes');
    expect(call.arguments, {'uri': 'u', 'sub': 'Backups', 'name': ''});
  });

  test('describe and rename use the channel and map lost and io', () async {
    final calls = <MethodCall>[];
    mock((c) async {
      calls.add(c);
      return switch (c.method) {
        'describe' => {'where': 'Google Drive › BubbleLibre', 'cloud': true},
        _ => null,
      };
    });
    const f = BackupFolder();
    expect(await f.describe('u'), (where: 'Google Drive › BubbleLibre', cloud: true));
    await f.rename('u', '', 'g.xlsx', 'h.xlsx');
    expect(calls[0].arguments, {'uri': 'u'});
    expect(calls[1].arguments, {'uri': 'u', 'sub': '', 'name': 'g.xlsx', 'to': 'h.xlsx'});
    mock((_) async => throw PlatformException(code: 'lost'));
    expect(f.describe('u'), throwsA(isA<FolderLost>()));
    expect(f.rename('u', '', 'g', 'h'), throwsA(isA<FolderLost>()));
    mock((_) async => throw PlatformException(code: 'io'));
    expect(f.rename('u', '', 'g', 'h'), throwsA(isA<PlatformException>()));
  });

  test('open sends the uri and maps lost', () async {
    final calls = <MethodCall>[];
    mock((c) async {
      calls.add(c);
      return 'app';
    });
    const f = BackupFolder();
    expect(await f.open('u'), 'app');
    expect(calls.single.method, 'open');
    expect(calls.single.arguments, {'uri': 'u'});
    mock((_) async => throw PlatformException(code: 'lost'));
    expect(f.open('u'), throwsA(isA<FolderLost>()));
  });
}
