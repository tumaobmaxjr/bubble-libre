import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const qrAsset = 'assets/support/maribank-card.png';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ux-batch Task 10: links open in the browser, so the only manifest addition is the query that lets Android see it.
  test('the manifest gains only the VIEW https and DOCUMENTS_PROVIDER queries', () {
    final manifest = XmlDocument.parse(File('android/app/src/main/AndroidManifest.xml').readAsStringSync()).rootElement;
    expect(manifest.childElements.map((e) => e.name.local),
        [...List.filled(6, 'uses-permission'), 'application', 'queries']); // 5 removals and VIBRATE
    String intent(XmlElement i) => i.childElements.map((e) => '${e.name.local} ${e.attributes.map((a) => a.value).join()}').join(', ');
    expect(manifest.getElement('queries')!.childElements.map(intent), [
      'action android.intent.action.PROCESS_TEXT, data text/plain',
      'action android.intent.action.VIEW, data https',
      'action android.content.action.DOCUMENTS_PROVIDER', // the app name Save to a folder shows
    ]);
  });

  test('pubspec pins url_launcher and lists the QR card', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\n  url_launcher: 6.3.3\n'));
    expect(pubspec, contains('\n    - $qrAsset\n'));
  });

  test('the bundled QR card is the owner\'s masked file (#21), byte for byte', () async {
    final data = await rootBundle.load(qrAsset);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    expect(bytes, File(qrAsset).readAsBytesSync());
    final sum = await Process.run('sha256sum', [qrAsset]);
    expect('${sum.stdout}'.split(' ').first, '74acf859f3e336a6054bb54faf1e78dfdf1ebc3c9a9f7c542a67917ff2499bfb');
    final image = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    expect((image.width, image.height), (558, 781));
  });
}
