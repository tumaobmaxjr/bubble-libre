import 'dart:convert';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/pdf.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/sheet_preview.dart';
import 'package:bubblelibre/widgets/zoom_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// A 1 x 1 white PNG.
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

Map<String, dynamic> _spec({int count = 20, int? perPage}) => {
      'id': 0,
      'name': 'Quiz',
      'paper': 'a4',
      'student_id_digits': 6,
      'per_page': ?perPage,
      'sections': [{'type': 'options', 'options': 4, 'count': count}],
    };

Template _template(Map<String, dynamic> spec) => Template.fromJson(layoutSheet(spec));

/// Real asset I/O (the marker table) needs real time, then the widget needs a frame.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump();
  }
}

/// A PDF's trailer carries a random document ID: two calls for the same sheet differ only there.
String _withoutId(List<int> pdf) => latin1.decode(pdf).replaceAll(RegExp(r'/ID\s*\[[^\]]*\]'), '');

/// Sets the form, builds the frame that starts the debounce, then waits [ms] (a pump with a duration waits first, builds after).
Future<void> _edit(WidgetTester tester, ValueNotifier<(Map<String, dynamic>, SheetInfo)> form, Map<String, dynamic> spec, int ms) async {
  form.value = (spec, const SheetInfo());
  await tester.pump();
  await tester.pump(Duration(milliseconds: ms));
}

final _info = SheetInfo(date: DateTime(2026, 1, 7), classes: const [('Kamagong', 0x2E7D32)], instructions: 'Bring a pencil.');

void main() {
  late List<Uint8List> asked;
  late List<double> dpis;
  Future<Uint8List> Function(Uint8List) raster = (_) async => _png;

  setUp(() {
    clearSheetPreviewCache();
    asked = [];
    dpis = [];
    raster = (pdf) async => _png;
  });

  Future<ValueNotifier<(Map<String, dynamic>, SheetInfo)>> pump(WidgetTester tester, {Brightness brightness = Brightness.light, SheetInfo info = const SheetInfo()}) async {
    final form = ValueNotifier((_spec(), info));
    await tester.pumpWidget(ProviderScope(
      overrides: [sheetRasterProvider.overrideWithValue((pdf, {double dpi = 96}) {
        asked.add(pdf);
        dpis.add(dpi);
        return raster(pdf);
      })],
      child: MaterialApp(
        theme: bubbleLibreTheme(brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder(
              valueListenable: form,
              builder: (_, v, _) => SheetPreview(specKey: jsonEncode(v.$1), template: () => _template(v.$1), info: v.$2),
            ),
          ),
        ),
      ),
    ));
    await _settle(tester);
    return form;
  }

  testWidgets('asks the renderer for exactly the bytes sheetPdf makes for the form values', (tester) async {
    await pump(tester, info: _info);
    final want = (await tester.runAsync(() => sheetPdf(_template(_spec()), info: _info)))!;
    expect(_withoutId(want), isNot(_withoutId((await tester.runAsync(() => sheetPdf(_template(_spec()))))!))); // the info shows
    expect(asked, hasLength(1));
    expect(_withoutId(asked.single), _withoutId(want));
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('changing per page or questions re-renders after the debounce, not before', (tester) async {
    final form = await pump(tester);
    await _edit(tester, form, _spec(perPage: 2), 250);
    await _settle(tester);
    expect(asked, hasLength(1));
    await tester.pump(const Duration(milliseconds: 100));
    await _settle(tester);
    expect(asked, hasLength(2));
    final half = (await tester.runAsync(() => sheetPdf(_template(_spec(perPage: 2)))))!;
    expect(_withoutId(asked.last), _withoutId(half));

    await _edit(tester, form, _spec(perPage: 2, count: 30), 350);
    await _settle(tester);
    expect(asked, hasLength(3));
  });

  testWidgets('typing fast renders once, and a form already seen is not rendered again', (tester) async {
    final form = await pump(tester);
    for (final n in [21, 22, 23]) {
      await _edit(tester, form, _spec(count: n), 100);
    }
    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(asked, hasLength(2));
    await _edit(tester, form, _spec(), 400); // back to the first form: cached
    await _settle(tester);
    expect(asked, hasLength(2));
  });

  testWidgets('keeps the last image while the next one renders', (tester) async {
    final form = await pump(tester);
    raster = (_) => Future.delayed(const Duration(hours: 1), () => _png);
    await _edit(tester, form, _spec(count: 30), 350);
    await _settle(tester);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text("Can't show the preview"), findsNothing);
    await tester.pump(const Duration(hours: 2)); // let the pending timer finish
  });

  testWidgets('a tap opens the same sheet full screen, sharper', (tester) async {
    await pump(tester);
    expect(find.byType(ZoomScreen), findsNothing);

    await tester.ensureVisible(find.textContaining('Tap to zoom in'));
    await tester.pump();
    await tester.tap(find.textContaining('Tap to zoom in'));
    await _settle(tester);
    expect(find.byType(ZoomScreen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(dpis, [96, greaterThanOrEqualTo(200)]);
    expect(asked.last, asked.first); // the very page of the thumbnail
    final big = tester.getSize(find.descendant(of: find.byType(ZoomScreen), matching: find.byType(Image)));
    expect(big.width / big.height, closeTo(210 / 297, .01), reason: 'the sheet keeps its shape');
    expect(big.height, greaterThan(400));
    expect(find.bySemanticsLabel(RegExp('^Preview of the sheet')), findsOneWidget);

    await tester.pageBack();
    await _settle(tester);
    expect(find.byType(ZoomScreen), findsNothing);
  });

  testWidgets('enlarged, a sharper page that fails keeps the one there', (tester) async {
    await pump(tester);
    raster = (_) async => throw Exception('out of memory');
    await tester.ensureVisible(find.textContaining('Tap to zoom in'));
    await tester.pump();
    await tester.tap(find.textContaining('Tap to zoom in'));
    await _settle(tester);
    expect(find.descendant(of: find.byType(ZoomScreen), matching: find.byType(Image)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (paper, perPage, says) in [('a4', null, 'A4'), ('letter', null, 'Letter'), ('a4', 2, 'A4')]) {
    testWidgets('names its paper: $paper, ${perPage ?? 1} per page', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [sheetRasterProvider.overrideWithValue((pdf, {double dpi = 96}) async => _png)],
        child: MaterialApp(theme: bubbleLibreTheme(Brightness.light), home: Scaffold(body: SingleChildScrollView(
          child: SheetPreview(specKey: '$paper$perPage', template: () => _template({..._spec(perPage: perPage), 'paper': paper})),
        ))),
      ));
      await _settle(tester);
      expect(find.text('$says · Tap to zoom in'), findsOneWidget);
    });
  }

  testWidgets('says so when the sheet cannot be shown, and does not open', (tester) async {
    raster = (_) async => throw Exception('no renderer');
    await pump(tester);
    expect(find.textContaining('Tap to zoom in'), findsNothing);
    await tester.tap(find.byType(SheetPreview));
    await _settle(tester);
    expect(find.byType(ZoomScreen), findsNothing);
    expect(find.text("Can't show the preview"), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('says so when the form has no sheet yet', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [sheetRasterProvider.overrideWithValue((pdf, {double dpi = 96}) async => _png)],
      child: MaterialApp(theme: bubbleLibreTheme(Brightness.light), home: Scaffold(body: SheetPreview(specKey: 'bad', template: () => _template({..._spec(), 'sections': [{'type': 'options', 'options': 4, 'count': 0}]})))),
    ));
    await _settle(tester);
    expect(find.text("Can't show the preview"), findsOneWidget);
  });

  testWidgets('is labelled, and says so when the page holds 2 sheets', (tester) async {
    final semantics = tester.ensureSemantics();
    final form = await pump(tester);
    expect(find.bySemanticsLabel('Preview of the sheet, A4 paper'), findsOneWidget);
    await _edit(tester, form, _spec(perPage: 2), 350);
    await _settle(tester);
    expect(find.bySemanticsLabel('Preview of the sheet, 2 sheets per A4 page, cut in half'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('dims the white page in dark mode', (tester) async {
    await pump(tester, brightness: Brightness.dark);
    expect(tester.widget<Opacity>(find.descendant(of: find.byType(SheetPreview), matching: find.byType(Opacity))).opacity, .8);
  });
}
