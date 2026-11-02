import 'package:flutter/material.dart';

import 'theme.dart';

void main() => runApp(const BubbleLibreApp());

class BubbleLibreApp extends StatelessWidget {
  const BubbleLibreApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Screens arrive in later tasks; until then the app opens on an empty sheet.
    return MaterialApp(title: 'BubbleLibre', theme: bubbleLibreTheme(), home: const Scaffold());
  }
}
