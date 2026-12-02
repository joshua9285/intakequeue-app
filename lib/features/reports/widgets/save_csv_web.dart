import 'dart:js_interop';

@JS('document.createElement')
external _Anchor _create(String tag);

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

bool download(String fileName, String text) {
  // The mark at the start tells Excel the file is UTF-8.
  _create('a')
    ..href = 'data:text/csv;charset=utf-8,%EF%BB%BF${Uri.encodeComponent(text)}'
    ..download = fileName
    ..click();
  return true;
}
