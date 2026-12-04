import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/features/display/board_display_screen.dart';
import 'package:intakequeue_app/features/display/display_board.dart';
import 'package:intakequeue_app/features/display/station_display_screen.dart';
import 'package:material_ui/material_ui.dart';

class _Source implements DisplaySource {
  final controller = StreamController<DisplaySnapshot>.broadcast();
  @override
  bool get isSample => false;
  @override
  Stream<DisplaySnapshot> watch() => controller.stream;
}

const _snapshot = DisplaySnapshot(
  boards: [
    DisplayBoard(
      stationId: 'ST1',
      stationName: 'Vital Signs',
      calling: [BoardNumber('A-020')],
      inService: [BoardNumber('A-019')],
      next: [BoardNumber('A-021'), BoardNumber('A-025', isPriority: true)],
      waitingCount: 4,
    ),
    DisplayBoard(stationId: 'ST4', stationName: 'Pharmacy', isPaused: true),
  ],
  notices: [DisplayNotice('Pharmacy on break until 1:00 PM.', stationId: 'ST4')],
);

/// The public display follows light mode as well as dark: readable, with no layout problems.
void main() {
  for (final brightness in Brightness.values) {
    for (final size in const [Size(1920, 1080), Size(390, 844), Size(360, 640)]) {
      for (final name in ['all stations', 'one station']) {
        testWidgets('$name, ${brightness.name} mode, ${size.width.toInt()} wide', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final handle = tester.ensureSemantics();
          final source = _Source();
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.displayFor(brightness),
              home: Scaffold(
                body: name == 'all stations'
                    ? BoardDisplayScreen(source: source)
                    : StationDisplayScreen(stationId: 'ST1', source: source),
              ),
            ),
          );
          source.controller.add(_snapshot);
          await tester.pump();

          expect(tester.takeException(), isNull, reason: 'layout problem');
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        });
      }
    }
  }

  test('the dark display is still the default', () {
    expect(AppTheme.display.brightness, Brightness.dark);
    expect(AppTheme.displayFor(Brightness.light).brightness, Brightness.light);
  });
}
