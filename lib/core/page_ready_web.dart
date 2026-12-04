import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Calls `window.intakeQueueReady()` from web/flutter_bootstrap.js, which fades out the loading screen.
void pageReady() {
  if (globalContext.has('intakeQueueReady')) globalContext.callMethod('intakeQueueReady'.toJS);
}
