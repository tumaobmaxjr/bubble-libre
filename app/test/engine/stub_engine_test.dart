import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bubblelibre/engine/capture.dart';
import 'package:camera/camera.dart' show XFile;
import 'package:bubblelibre/engine/engine.dart';
import 'package:bubblelibre/engine/stub_engine.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';

const _png = [0x89, 0x50, 0x4E, 0x47];

void main() {
  final template = Template.fromJson(
      jsonDecode(File('test/fixtures/sheet_20-abcd.json').readAsStringSync())['template'] as Map<String, dynamic>);
  final photo = Uint8List.fromList([1, 2, 3]);

  test('stub returns its script in order, then ScanFailure', () async {
    final a = ScanOutcome(templateId: 1001, responses: {'q1': 'A'}, flags: []);
    final b = ScanOutcome(templateId: 1001, responses: {'q1': null}, flags: [Flag(questionId: 'q1', reason: 'blank', cells: [])]);
    final engine = StubEngine([() => a, () => b]);
    expect(await engine.scan(photo, {template.id: template}), same(a));
    expect(await engine.scan(photo, {template.id: template}), same(b));
    await expectLater(engine.scan(photo, {template.id: template}),
        throwsA(isA<ScanFailure>().having((f) => f.message, 'message', 'no more stub sheets')));
  });

  test('stub from fixtures returns the engine scan outputs in order, then ScanFailure', () async {
    final files = Directory('test/fixtures/scans').listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(files, hasLength(12));
    final engine = StubEngine.fromFixtures('test/fixtures/scans');
    for (final f in files) {
      final want = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final got = await engine.scan(photo, {template.id: template});
      expect(got.templateId, want['template_id'], reason: f.path);
      expect(got.responses, want['responses'], reason: f.path);
      expect([
        for (final fl in got.flags)
          {'question': fl.questionId, 'reason': fl.reason, 'cells': [for (final (r, c) in fl.cells) [r, c]],
            'suggestion': fl.suggestion}
      ], want['flags'], reason: f.path);
      expect(got.nameCropPng!.sublist(0, 4), _png);
      expect(got.flagCropsPng.keys.toSet(), {for (final fl in got.flags) fl.questionId});
      for (final crop in got.flagCropsPng.values) {
        expect(crop.sublist(0, 4), _png);
      }
    }
    await expectLater(engine.scan(photo, {template.id: template}), throwsA(isA<ScanFailure>()));
  });

  test('fake capture source: the shutter returns its fixed bytes, capture() the auto photos in turn', () async {
    final fake = FakeCaptureSource(photo, auto: [Uint8List.fromList([1])]);
    expect(await fake.takeNow(), photo);
    expect(await fake.capture(), [1]);
  });

  test('a camera photo is read, then deleted from the camera cache: full photos are never kept', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/photo.jpg')..writeAsBytesSync([7, 8, 9]);
    expect(await readAndDelete(() async => XFile(file.path)), [7, 8, 9]);
    expect(file.existsSync(), isFalse);
  });
}
