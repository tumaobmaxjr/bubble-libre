import 'package:bubblelibre/data/db.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a cancelled live stream does not load again on the next write', () async {
    final db = AppDb.memory();
    addTearDown(db.close);
    var loads = 0;
    final sub = db.live(() async => ++loads).listen(null);
    await pumpEventQueue();
    expect(loads, 1);
    await db.addClassList('Period 3');
    await pumpEventQueue();
    expect(loads, 2, reason: 'a write reloads while listening');

    // Not awaited, as a widget's dispose does not: a generator parked in `await for` only finishes its cancel at the next write.
    sub.cancel();
    await pumpEventQueue();
    await db.addClassList('Period 4');
    await pumpEventQueue();
    expect(loads, 2);
  });
}
