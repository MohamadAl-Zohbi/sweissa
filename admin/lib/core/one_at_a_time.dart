/// Protection against double clicks.
///
/// A button only turns grey on the next screen refresh, so a fast second
/// click can start the same action again (two payments, two records, two
/// dialogs). [oneAtATime] ignores a click while another guarded action is
/// still running. Returns null when the click was ignored.
///
/// Saves INSIDE a dialog use their own "already saving" check instead
/// (the button that opened the dialog is still running at that moment).
bool _running = false;

Future<T?> oneAtATime<T>(Future<T> Function() action) async {
  if (_running) return null;
  _running = true;
  try {
    return await action();
  } finally {
    _running = false;
  }
}
