import 'save_csv_stub.dart' if (dart.library.js_interop) 'save_csv_web.dart' as platform;

/// One CSV line per row. Cells with commas or quotes are quoted.
String toCsv(List<List<Object?>> rows) {
  String cell(Object? v) {
    var s = '${v ?? ''}';
    // A cell that starts like a formula stays text when opened in Excel.
    if (v is String && RegExp(r'^[=+\-@]').hasMatch(s)) s = "'$s";
    return RegExp('[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return rows.map((r) => r.map(cell).join(',')).join('\r\n');
}

/// Downloads [rows] as a file that Excel opens. False when this is not a browser.
bool saveCsv(String fileName, List<List<Object?>> rows) => platform.download(fileName, toCsv(rows));
