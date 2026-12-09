import 'dart:js_interop';

@JS('navigator.userAgent')
external String get _userAgent;

@JS('navigator.maxTouchPoints')
external int? get _maxTouchPoints;

@JS('navigator.standalone')
external bool? get _iosStandalone;

@JS('window.matchMedia')
external _MediaQueryList _matchMedia(String query);

extension type _MediaQueryList(JSObject _) implements JSObject {
  external bool get matches;
}

/// iPhone / iPad (iPadOS says "Macintosh" but has a touch screen).
bool get isIosBrowser {
  final ua = _userAgent;
  if (RegExp('iPhone|iPad|iPod').hasMatch(ua)) return true;
  return ua.contains('Macintosh') && (_maxTouchPoints ?? 0) > 1;
}

/// Opened from the Home Screen icon (not inside a browser tab).
bool get isStandaloneApp {
  if (_iosStandalone == true) return true;
  try {
    return _matchMedia('(display-mode: standalone)').matches;
  } catch (_) {
    return false;
  }
}
