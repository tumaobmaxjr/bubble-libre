/// A backup, restore or export is running. Global: a restore rebuilds the screen that started it.
bool _running = false;

/// Runs [work] unless a backup, restore or gradebook export is already running, whose second tap does nothing.
Future<void> runExclusive(Future<void> Function() work) async {
  if (_running) return;
  _running = true;
  try {
    await work();
  } finally {
    _running = false;
  }
}

/// Whether [runExclusive] would skip its work now.
bool get exclusiveBusy => _running;
