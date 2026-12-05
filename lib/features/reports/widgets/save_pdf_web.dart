import 'dart:js_interop';
import 'dart:typed_data';

@JS('document.createElement')
external _Anchor _create(String tag);

@JS('document.body.appendChild')
external void _append(_Anchor anchor);

@JS('URL.createObjectURL')
external String _objectUrl(_Blob blob);

@JS('URL.revokeObjectURL')
external void _revoke(String url);

extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts, JSAny options);
}

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
  external void remove();
}

/// The usual way to save a file in a browser: a file address made from the bytes, a link that is on the page when
/// it is clicked, and cleaned up afterwards. The browser then names the file [fileName].
bool download(String fileName, Uint8List bytes) {
  final url = _objectUrl(_Blob([bytes.toJS].toJS, {'type': 'application/pdf'}.jsify()!));
  final link = _create('a')
    ..href = url
    ..download = fileName;
  _append(link);
  link.click();
  link.remove();
  // The download has started by then; the address is only freed so the page does not keep the file.
  Future<void>.delayed(const Duration(minutes: 1), () => _revoke(url));
  return true;
}
