import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// supabase_flutter sorts DESCENDING when `ascending` is left out, so `.order('step_order')` put the stations
/// in reverse and would also reverse queue order and times. Found on the live display on 3 Dec 2026.
/// Every `.order(...)` in the repositories must say which way it sorts.
void main() {
  test('every .order() in lib/data says ascending: true or false', () {
    final missing = <String>[];
    for (final file in Directory('lib/data').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains('.order(') && !lines[i].contains('ascending')) {
          missing.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(missing, isEmpty, reason: 'These sort descending by accident:\n${missing.join('\n')}');
  });
}
