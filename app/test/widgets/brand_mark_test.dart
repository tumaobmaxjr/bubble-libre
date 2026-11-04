import 'dart:ui' as ui;

import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/brand_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the mark is the Bubble grid: yellow bubble, paper bubble, empty rings, on a graphite tile', (tester) async {
    const size = 88.0; // 2 px per canvas unit
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        theme: bubbleLibreTheme(Brightness.dark),
        home: Center(child: RepaintBoundary(key: key, child: const BrandMark(size: size)))));
    final image = await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await boundary.toImage();
      return (img, (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!);
    });
    int at(double x, double y) {
      final data = image!.$2;
      final o = ((y * 2).round() * image.$1.width + (x * 2).round()) * 4;
      return 0xFF000000 | data.getUint8(o) << 16 | data.getUint8(o + 1) << 8 | data.getUint8(o + 2);
    }

    expect(at(14, 15), 0xFFFFE14D, reason: 'the marked bubble is yellow');
    expect(at(30, 30), 0xFFFBFBF8, reason: 'the filled bubble is paper');
    expect(at(30, 15), 0xFF1B1E21, reason: 'an empty bubble is hollow');
    expect(at(30, 15 - 4.4), 0xFFFBFBF8, reason: 'with a paper ring');
    expect(at(22, 22), 0xFF1B1E21, reason: 'the tile is graphite in any theme');
  });
}
