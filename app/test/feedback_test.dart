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
  late int haptics;
  var throwing = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    db = AppDb.memory();
    beeps = [];
    haptics = 0;
    throwing = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (throwing) throw PlatformException(code: 'boom');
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
    expect(haptics, 1);
  });

  test('sound: needs check beeps, no haptic', () async {
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.sound);
    await f.signal(ScanSignal.needsCheck);
    expect(beeps, ['check']);
    expect(haptics, 0);
  });

  test('vibrate: needs check vibrates twice, no beep', () async {
    final f = ScanFeedback(db);
    await f.setMode(FeedbackMode.vibrate);
    await f.signal(ScanSignal.needsCheck);
    expect(beeps, isEmpty);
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
}
