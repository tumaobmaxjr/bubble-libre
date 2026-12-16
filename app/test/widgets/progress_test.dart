import 'dart:async';

import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/progress.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/harness.dart';

void main() {
  setUpAll(loadBundledFont);

  /// A page with a button that runs [work] behind withProgress; taps on the page count in [taps].
  Future<List<Object?>> pump(WidgetTester tester, Future<Object?> Function() work,
      {ValueListenable<double>? value, bool reducedMotion = false, Brightness brightness = Brightness.light}) async {
    final out = <Object?>[];
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: bubbleLibreTheme(brightness),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion), child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                try {
                  out.add(await withProgress(Navigator.of(context), 'Making the sheets…', work, value: value));
                } catch (e) {
                  out.add('threw $e');
                }
              },
              child: const Text('Go'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Go'));
    await tester.pump();
    return out;
  }

  testWidgets('even quick work shows the bar at once, and keeps it half a second', (tester) async {
    final out = await pump(tester, () => Future.delayed(const Duration(milliseconds: 50), () => 'done'));
    await tester.pump();
    expect(find.byType(ProgressBar), findsOneWidget);
    expect(tester.getSize(find.byType(ProgressBar)).height, greaterThanOrEqualTo(6));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProgressBar), findsOneWidget);
    expect(out, isEmpty);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.byType(ProgressBar), findsNothing);
    expect(out, ['done']);
  });

  testWidgets('slow work shows the bar and the label, blocks the page, and leaves nothing behind', (tester) async {
    final handle = tester.ensureSemantics();
    final out = await pump(tester, () => Future.delayed(const Duration(seconds: 1), () => 'done'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ProgressBar), findsOneWidget);
    expect(find.text('Making the sheets…'), findsOneWidget);
    expect(find.bySemanticsLabel('Making the sheets…'), findsWidgets);
    await tester.tap(find.text('Go'), warnIfMissed: false); // under the barrier: nothing starts twice
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProgressBar), findsNothing);
    expect(find.text('Making the sheets…'), findsNothing);
    expect(out, ['done']);
    handle.dispose();
  });

  testWidgets('work that throws closes the bar and rethrows', (tester) async {
    final out = await pump(tester, () => Future.delayed(const Duration(seconds: 1), () => throw StateError('disk full')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ProgressBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProgressBar), findsNothing);
    expect(out.single, contains('disk full'));
  });

  testWidgets('a known size fills the bar', (tester) async {
    final value = ValueNotifier(0.5);
    final done = Completer<Object?>();
    await pump(tester, () => done.future, value: value);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.5);
    value.value = 0.75;
    await tester.pump();
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.75);
    done.complete('done');
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('reduced motion shows a still bar', (tester) async {
    final done = Completer<Object?>();
    await pump(tester, () => done.future, reducedMotion: true);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, isNotNull);
    done.complete(null);
    await tester.pump(const Duration(milliseconds: 400));
  });

  for (final b in Brightness.values) {
    testWidgets('progress bar golden ${b.name}', (tester) async {
      final done = Completer<Object?>();
      await pump(tester, () => done.future, brightness: b, reducedMotion: true); // still bar: a stable golden
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 300)); // the fade-in is over
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/progress_bar${b == Brightness.dark ? '_dark' : ''}.png'));
      done.complete(null);
      await tester.pump(const Duration(milliseconds: 400));
    });
  }
}
