import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('bubblelibre/feedback');
  late AppDb db;
  late List<Object?> beeps;
  late List<Object?> vibes;
  late int haptics;
  var throwing = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    db = AppDb.memory();
    beeps = [];
    vibes = [];
    haptics = 0;
    throwing = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (throwing && call.method == 'beep') throw PlatformException(code: 'boom');
      if (call.method == 'vibrate') {
        vibes.add(call.arguments);
        return null;
      }
      beeps.add(call.arguments);
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics++;
      return null;
    });
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    await db.close();
  });

  test('both: saved beeps once and vibrates once', () async {
    await ScanFeedback(db).signal(ScanSignal.saved);
    expect(beeps, ['saved']);
    expect(vibes, ['saved']);
  });

  test('sound: needs check beeps, no haptic', () async {
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.sound);
    await f.signal(ScanSignal.needsCheck);
    expect(beeps, ['check']);
    expect(vibes, isEmpty);
  });

  test('vibrate: needs check vibrates twice, no beep', () async {
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.vibrate);
    await f.signal(ScanSignal.needsCheck);
    expect(beeps, isEmpty);
    expect(vibes, ['check']);
  });

  test('off: no beep and no vibration', () async {
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.off);
    await f.signal(ScanSignal.needsCheck);
    expect(beeps, isEmpty);
    expect(vibes, isEmpty);
  });

  test('a mode is what its beep and vibrate switches say', () {
    expect(FeedbackMode.of(beeps: true, vibrates: true), FeedbackMode.both);
    expect(FeedbackMode.of(beeps: true, vibrates: false), FeedbackMode.sound);
    expect(FeedbackMode.of(beeps: false, vibrates: true), FeedbackMode.vibrate);
    expect(FeedbackMode.of(beeps: false, vibrates: false), FeedbackMode.off);
  });

  test('a failing beep still vibrates in both mode', () async {
    throwing = true;
    await ScanFeedback(db).signal(ScanSignal.needsCheck);
    expect(vibes, ['check']);
  });

  test('off Android, vibration falls back to haptic feedback', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.vibrate);
    await f.signal(ScanSignal.needsCheck);
    expect(vibes, isEmpty);
    expect(haptics, 2);
  });

  test('mode defaults to both and is remembered', () async {
    final f = ScanFeedback(db);
    expect(await f.mode(), FeedbackMode.both);
    await f.setMode(FeedbackMode.sound);
    expect(await f.mode(), FeedbackMode.sound);
  });

  test('a failing channel does not throw', () async {
    throwing = true;
    await ScanFeedback(db).signal(ScanSignal.saved);
  });

  test('moved_signal_differs_from_saved_and_check', () async {
    await ScanFeedback(db).signal(ScanSignal.moved);
    expect(beeps, ['moved']);
    expect(vibes, ['moved']);
    expect(beeps.first, isNot(anyOf('saved', 'check')));
  });

  test('moved signal respects the sound and vibrate switches', () async {
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.sound);
    await f.signal(ScanSignal.moved);
    expect(beeps, ['moved']);
    expect(vibes, isEmpty);
    await f.setMode(FeedbackMode.vibrate);
    await f.signal(ScanSignal.moved);
    expect(beeps, ['moved']);
    expect(vibes, ['moved']);
    await f.setMode(FeedbackMode.off);
    await f.signal(ScanSignal.moved);
    expect(beeps, hasLength(1));
    expect(vibes, hasLength(1));
  });
}
