/// Beep and vibration when a sheet is scanned. Never allowed to break a scan.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'data/db.dart';

enum FeedbackMode {
  both(true, true),
  sound(true, false),
  vibrate(false, true),
  off(false, false);

  const FeedbackMode(this.beeps, this.vibrates);
  final bool beeps, vibrates;

  static FeedbackMode of({required bool beeps, required bool vibrates}) =>
      values.firstWhere((m) => m.beeps == beeps && m.vibrates == vibrates);
}

enum ScanSignal { saved, needsCheck }

class ScanFeedback {
  ScanFeedback(this.db, {this.channel = const MethodChannel('bubblelibre/feedback')});

  final AppDb db;
  final MethodChannel channel;
  static const _key = 'scan_feedback';

  Future<FeedbackMode> mode() async {
    final v = await db.getPref(_key);
    return FeedbackMode.values.where((m) => m.name == v).firstOrNull ?? FeedbackMode.both;
  }

  Future<void> setMode(FeedbackMode m) => db.setPref(_key, m.name);

  Future<void> signal(ScanSignal s) async {
    try {
      final m = await mode();
      final check = s == ScanSignal.needsCheck;
      final android = defaultTargetPlatform == TargetPlatform.android;
      // Separate try blocks: a failed beep must not cancel the vibration, nor the reverse.
      if (m.beeps) {
        try {
          if (android) {
            await channel.invokeMethod('beep', check ? 'check' : 'saved');
          } else {
            await SystemSound.play(SystemSoundType.click);
          }
        } catch (_) {}
      }
      if (m.vibrates) {
        try {
          if (android) {
            // HapticFeedback is faint on Android and silent if touch feedback is off.
            await channel.invokeMethod('vibrate', check ? 'check' : 'saved');
          } else {
            await HapticFeedback.heavyImpact();
            if (check) {
              await Future<void>.delayed(const Duration(milliseconds: 120));
              await HapticFeedback.heavyImpact();
            }
          }
        } catch (_) {}
      }
    } catch (_) {
      // Feedback is a nicety; a failure here must not lose a scan.
    }
  }
}
