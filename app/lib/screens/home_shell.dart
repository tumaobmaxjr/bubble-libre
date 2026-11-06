import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/app_bottom_bar.dart';
import 'class_lists_screen.dart';
import 'quizzes_screen.dart';

/// The first screen: Quizzes or Classes, with the bottom bar. Pushed screens that want the bar add [AppBottomBar].
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    return Scaffold(
      body: IndexedStack(index: tab, children: const [QuizzesScreen(), ClassListsScreen()]),
      bottomNavigationBar: AppBottomBar(selected: tab),
    );
  }
}
