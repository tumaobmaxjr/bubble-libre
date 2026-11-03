/// Beep and vibration when a sheet is scanned. Never allowed to break a scan.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'data/db.dart';

enum FeedbackMode { both, sound, vibrate }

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
      if (m != FeedbackMode.vibrate) {
        if (defaultTargetPlatform == TargetPlatform.android) {
          await channel.invokeMethod('beep', check ? 'check' : 'saved');
        } else {
          await SystemSound.play(SystemSoundType.click);
        }
      }
      if (m != FeedbackMode.sound) {
        await HapticFeedback.heavyImpact();
        if (check) {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          await HapticFeedback.heavyImpact();
        }
      }
    } catch (_) {
      // Feedback is a nicety; a failure here must not lose a scan.
    }
  }
}
