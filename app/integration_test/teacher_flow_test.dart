// test/teacher_flow.dart on a real phone, alone:
//
//   flutter test integration_test/teacher_flow_test.dart -d <id from `flutter devices`> --no-uninstall
//
// ALWAYS --no-uninstall. A debug build is its own app (org.bubblelibre.bubblelibre.debug), but with no debug APK
// in build/ yet, flutter reads the release id from build.gradle.kts and uninstalls THAT app when the test ends,
// with the teacher's data.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/flow_helpers.dart';
import '../test/teacher_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first run, class, quiz and key, scan, check, results, exports, backup', (tester) async {
    // The photos ship in debug builds only: android/app/src/debug/assets/flutter_assets/flow links to them.
    final files = {
      for (final name in fixtureNames) name: Uint8List.sublistView(await rootBundle.load('flow/$name')),
    };
    await teacherFlow(tester, (name) => files[name]!);
  });
}
