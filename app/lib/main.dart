import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_state.dart';
import 'screens/home_shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  try {
    await recoverDbFiles(await container.read(dbFileProvider)(), await container.read(tempDirProvider)());
    await container.read(clearPickedFilesProvider)();
  } catch (_) {} // the app must still open; a kept .old file is tried again at the next launch
  await container.read(themeModeProvider.notifier).loaded;
  runApp(UncontrolledProviderScope(container: container, child: const BubbleLibreApp()));
}

class BubbleLibreApp extends ConsumerWidget {
  const BubbleLibreApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        title: 'BubbleLibre',
        theme: bubbleLibreTheme(),
        darkTheme: bubbleLibreTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        // A restored backup is a new database: every screen starts again on it.
        home: HomeShell(key: ValueKey(ref.watch(dbProvider))),
      );
}
