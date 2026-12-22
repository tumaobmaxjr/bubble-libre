import 'package:flutter/material.dart';

/// Asks before Back, or a close button's `maybePop`, throws away what the teacher did on [child].
/// A plain `Navigator.pop`, as after a save, never asks.
class LeaveGuard extends StatelessWidget {
  const LeaveGuard({super.key, required this.changed, required this.lost, required this.child});

  /// Whether leaving now loses something; asked at the moment of going back.
  final bool Function() changed;

  /// What is lost: "Your changes will be lost."
  final String lost;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) async {
          if (popped) return;
          final nav = Navigator.of(context);
          if (changed() && !await _ask(context)) return;
          if (context.mounted && nav.canPop()) nav.pop();
        },
        child: child,
      );

  Future<bool> _ask(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: Text(lost),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
            FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
          ],
        ),
      ) ??
      false;
}
