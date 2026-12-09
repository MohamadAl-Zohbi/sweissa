// What kind of browser runs the web app (web only; other platforms: false).
export 'web_platform_stub.dart'
    if (dart.library.js_interop) 'web_platform_web.dart';
