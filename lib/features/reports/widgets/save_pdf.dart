import 'dart:typed_data';

import 'save_pdf_stub.dart' if (dart.library.js_interop) 'save_pdf_web.dart' as platform;

/// Downloads [bytes] as a PDF file the browser can open, print or share. False when this is not a browser.
bool savePdf(String fileName, Uint8List bytes) => platform.download(fileName, bytes);
