import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../whats_new.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/whats_new_sheet.dart';
import 'class_lists_screen.dart';
import 'quizzes_screen.dart';

/// The first screen: Quizzes or Classes, with the bottom bar. Pushed screens that want the bar add [AppBottomBar].
/// After an update it shows once what is new, as main() found it.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = ref.read(whatsNewPendingProvider);
      if (pending.isEmpty || !mounted) return;
      ref.read(whatsNewPendingProvider.notifier).set(const []);
      showWhatsNew(context, pending);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(homeTabProvider);
    return Scaffold(
      body: IndexedStack(index: tab, children: const [QuizzesScreen(), ClassListsScreen()]),
      bottomNavigationBar: AppBottomBar(selected: tab),
    );
  }
}
