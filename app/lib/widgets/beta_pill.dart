import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_version.dart';
import '../theme.dart';

const betaNote = 'Test build: things may change. Keep the paper sheets until the scores are in your gradebook.';

/// True on a beta build. Until Android answers it is pubspec's version, which is what this build was made from.
bool watchBeta(WidgetRef ref) => isBetaVersion(ref.watch(appVersionProvider).value ?? pubspecVersion);

/// The yellow BETA tag; nothing on a stable build.
class BetaPill extends ConsumerWidget {
  const BetaPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!watchBeta(ref)) return const SizedBox.shrink();
    return Semantics(
      label: 'Beta test build',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: const ShapeDecoration(color: Color(0xFFFFE14D), shape: StadiumBorder()),
        // ink on yellow in both themes: the yellow is the brand's, not the palette's
        child: Text('BETA', style: sheetText(11, weight: FontWeight.w800, color: const Color(0xFF1B1E21)).copyWith(letterSpacing: 0.5, height: 1)),
      ),
    );
  }
}
