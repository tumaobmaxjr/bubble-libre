import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_state.dart';
import 'data/auto_backup.dart';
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

class BubbleLibreApp extends ConsumerStatefulWidget {
  const BubbleLibreApp({super.key});

  @override
  ConsumerState<BubbleLibreApp> createState() => _BubbleLibreAppState();
}

class _BubbleLibreAppState extends ConsumerState<BubbleLibreApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Leaving the app is when new sheets are backed up into the teacher's folder; the screens reload on resume.
    _lifecycle = AppLifecycleListener(
      onHide: () async {
        try {
          await runAutoBackup(ref.read(dbProvider), ref.read(backupFolderProvider), await ref.read(tempDirProvider)(), DateTime.now());
        } catch (e) {
          debugPrint('automatic backup failed: ${e.runtimeType}');
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'BubbleLibre',
        theme: bubbleLibreTheme(),
        darkTheme: bubbleLibreTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        // A restored backup is a new database: every screen starts again on it.
        home: HomeShell(key: ValueKey(ref.watch(dbProvider))),
      );
}
