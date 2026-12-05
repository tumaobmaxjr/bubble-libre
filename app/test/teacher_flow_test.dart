// teacher_flow.dart with the rest of `flutter test`, so it is checked without a phone.
import 'dart:io';

import 'package:flutter/widgets.dart' show Size;

import 'package:bubblelibre/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screens/harness.dart';
import 'teacher_flow.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('first run, class, quiz and key, scan, check, results, exports, backup', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final temp = Directory.systemTemp.createTempSync('teacher-flow');
    addTearDown(() => temp.deleteSync(recursive: true));
    // no PDF renderer and no path_provider on this machine: the phone has both
    await teacherFlow(tester, (name) => File('test/fixtures/flow/$name').readAsBytesSync(),
        overrides: [sheetRasterProvider.overrideWithValue(fakeSheetRaster), tempDirProvider.overrideWithValue(() async => temp)]);
  });
}
