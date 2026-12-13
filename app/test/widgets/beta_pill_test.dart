import 'package:bubblelibre/app_version.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/widgets/beta_pill.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart';

void main() {
  test('only a version with -beta is a beta', () {
    expect(isBetaVersion('1.0.0-beta.1 (495)'), isTrue);
    expect(isBetaVersion('1.0.0 (500)'), isFalse);
    expect(isBetaVersion('1.2.0 (5)'), isFalse);
  });

  for (final (version, beta) in [('1.0.0-beta.2 (510)', true), ('1.2.0 (5)', false)]) {
    final shows = beta ? findsOneWidget : findsNothing;

    testWidgets('Quizzes shows BETA only on a beta: $version', (tester) async {
      await pumpScreen(tester, testDb(tester), const QuizzesScreen(), version: null, overrides: [appVersionProvider.overrideWith((ref) async => version)]);
      await tester.pumpAndSettle();
      expect(find.text('BETA'), shows);
      expect(find.bySemanticsLabel(RegExp('Beta test build')), shows);
    });

    testWidgets('Settings, About shows BETA and the test-build line only on a beta: $version', (tester) async {
      await pumpScreen(tester, testDb(tester), const SettingsScreen(), height: 2400, version: null, overrides: [appVersionProvider.overrideWith((ref) async => version)]);
      await tester.pumpAndSettle();
      expect(find.text('BETA'), shows);
      expect(find.text(betaNote), shows);
    });
  }
}
