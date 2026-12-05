import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const qrAsset = 'assets/support/maribank-card.png';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ux-batch Task 10: links open in the browser, so the only manifest addition is the query that lets Android see it.
  test('the manifest gains only the VIEW https query', () {
    final manifest = XmlDocument.parse(File('android/app/src/main/AndroidManifest.xml').readAsStringSync()).rootElement;
    expect(manifest.childElements.map((e) => e.name.local),
        ['uses-permission', 'uses-permission', 'uses-permission', 'application', 'queries']);
    String intent(XmlElement i) => i.childElements.map((e) => '${e.name.local} ${e.attributes.map((a) => a.value).join()}').join(', ');
    expect(manifest.getElement('queries')!.childElements.map(intent), [
      'action android.intent.action.PROCESS_TEXT, data text/plain',
      'action android.intent.action.VIEW, data https',
    ]);
  });

  test('pubspec pins url_launcher and lists the QR card', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\n  url_launcher: 6.3.3\n'));
    expect(pubspec, contains('\n    - $qrAsset\n'));
  });

  test('the bundled QR card is the owner\'s file, byte for byte', () async {
    final data = await rootBundle.load(qrAsset);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    expect(bytes, File(qrAsset).readAsBytesSync());
    final sum = await Process.run('sha256sum', [qrAsset]);
    expect('${sum.stdout}'.split(' ').first, 'a6df14804e6ac4c761ff5eb1b8a8d2dab9d5ac232e274b5dd576a443531fdadf');
    final image = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    expect((image.width, image.height), (558, 781));
  });
}
