/// Tells the web page that the app has drawn its first screen, so the loading screen in
/// web/index.html can go. Does nothing in tests and outside a browser.
library;

export 'page_ready_stub.dart' if (dart.library.js_interop) 'page_ready_web.dart';
