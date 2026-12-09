/// Not a browser: never an iPhone browser, never "added to Home Screen".
bool get isIosBrowser => false;

/// Opened from the Home Screen icon (not inside a browser tab).
bool get isStandaloneApp => false;
