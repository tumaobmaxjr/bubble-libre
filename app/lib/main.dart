import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/quizzes_screen.dart';
import 'theme.dart';

void main() => runApp(const ProviderScope(child: BubbleLibreApp()));

class BubbleLibreApp extends StatelessWidget {
  const BubbleLibreApp({super.key});

  @override
  Widget build(BuildContext context) =>
      MaterialApp(title: 'BubbleLibre', theme: bubbleLibreTheme(),
        darkTheme: bubbleLibreTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const QuizzesScreen());
}
