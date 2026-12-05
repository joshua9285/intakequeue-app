import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('document.createElement')
external _Anchor _create(String tag);

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

/// A report PDF is a few hundred KB at most, so a data address is enough and needs no cleanup afterwards.
bool download(String fileName, Uint8List bytes) {
  _create('a')
    ..href = 'data:application/pdf;base64,${base64Encode(bytes)}'
    ..download = fileName
    ..click();
  return true;
}
