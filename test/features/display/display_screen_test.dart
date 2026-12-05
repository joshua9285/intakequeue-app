import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/features/display/board_display_screen.dart';
import 'package:intakequeue_app/features/display/display_board.dart';
import 'package:intakequeue_app/features/display/display_widgets.dart';
import 'package:intakequeue_app/features/display/station_display_screen.dart';
import 'package:material_ui/material_ui.dart';

/// A source the test controls: push snapshots or errors by hand.
class _ManualSource implements DisplaySource {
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
      next: [BoardNumber('A-021')],
      waitingCount: 1,
    ),
    DisplayBoard(
      stationId: 'ST3',
      stationName: 'Consultation',
      calling: [BoardNumber('A-012')],
      inService: [BoardNumber('A-011')],
      next: [BoardNumber('A-013'), BoardNumber('A-020', isPriority: true)],
      waitingCount: 9,
    ),
    DisplayBoard(stationId: 'ST4', stationName: 'Pharmacy', isPaused: true),
  ],
  notices: [DisplayNotice('Pharmacy on break until 1:00 PM.', stationId: 'ST4')],
);

void main() {
  Future<_ManualSource> show(WidgetTester tester, Widget Function(_ManualSource) screen) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = _ManualSource();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.display,
        home: Scaffold(body: screen(source)),
      ),
    );
    return source;
  }

  group('all stations', () {
    testWidgets('shows every station with its number now serving and the next numbers', (tester) async {
      final source = await show(tester, (s) => BoardDisplayScreen(source: s));
      source.controller.add(_snapshot);
      await tester.pump();

      expect(find.text('RHU Luisiana queue'), findsOneWidget);
      expect(find.text('Vital Signs'), findsOneWidget);
      expect(find.text('A-012'), findsOneWidget);
      // Priority numbers carry a small purple P, the same colour as the Priority badge.
      expect(find.textContaining('A-013   A-020', findRichText: true), findsOneWidget);
      expect(find.byType(PriorityMark), findsWidgets);
      expect(find.text('Now calling'), findsWidgets);
      expect(find.text('Now serving'), findsNothing);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Pharmacy on break until 1:00 PM.'), findsOneWidget);
      expect(find.textContaining('Live · last update'), findsOneWidget);
    });

    testWidgets('a dropped connection says Reconnecting and keeps the last numbers', (tester) async {
      final source = await show(tester, (s) => BoardDisplayScreen(source: s));
      source.controller.add(_snapshot);
      await tester.pump();
      source.controller.addError(Exception('connection lost'));
      await tester.pump();

      expect(find.textContaining('Reconnecting · last update'), findsOneWidget);
      expect(find.text('A-012'), findsOneWidget);

      source.controller.add(_snapshot);
      await tester.pumpAndSettle();
      expect(find.textContaining('Reconnecting'), findsNothing);
    });

    // Bug log row 3 (4 Dec): a station serving B-001 with no one called showed "Now serving —".
    for (final size in [const Size(1920, 1080), const Size(800, 1000), const Size(390, 844)]) {
      testWidgets('a number in service is shown when none is called (${size.width.toInt()} wide)', (tester) async {
        final source = await show(tester, (s) => BoardDisplayScreen(source: s));
        tester.view.physicalSize = size;
        source.controller.add(
          const DisplaySnapshot(
            boards: [
              DisplayBoard(stationId: 'ST2', stationName: 'PhilHealth', inService: [BoardNumber('B-001')]),
              DisplayBoard(stationId: 'ST3', stationName: 'Consultation', calling: [BoardNumber('A-012')]),
            ],
          ),
        );
        await tester.pump();

        expect(find.text('B-001'), findsOneWidget);
        expect(find.text('A-012'), findsOneWidget);
        expect(find.text('In service'), findsOneWidget);
        expect(find.text('—'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('one station', () {
    testWidgets('shows the called number, in service, next and how many more are waiting', (tester) async {
      final source = await show(tester, (s) => StationDisplayScreen(stationId: 'ST3', source: s));
      source.controller.add(_snapshot);
      await tester.pump();

      expect(find.text('Consultation'), findsOneWidget);
      expect(find.text('A-012'), findsOneWidget);
      expect(find.text('A-011'), findsOneWidget);
      expect(find.text('A-013'), findsOneWidget);
      expect(find.text('Priority'), findsOneWidget);
      expect(find.text('+ 7 more waiting'), findsOneWidget);
      // Another station's notice is not shown here.
      expect(find.text('Pharmacy on break until 1:00 PM.'), findsNothing);
    });

    testWidgets('a paused station says so, with its own notice', (tester) async {
      final source = await show(tester, (s) => StationDisplayScreen(stationId: 'ST4', source: s));
      source.controller.add(_snapshot);
      await tester.pump();

      expect(find.textContaining('paused'), findsOneWidget);
      expect(find.text('Pharmacy on break until 1:00 PM.'), findsOneWidget);
      expect(find.text('No number called yet'), findsOneWidget);
      expect(find.text('No one waiting'), findsOneWidget);
    });

    testWidgets('an unknown station says so instead of showing another station', (tester) async {
      final source = await show(tester, (s) => StationDisplayScreen(stationId: 'ST9', source: s));
      source.controller.add(_snapshot);
      await tester.pump();
      expect(find.text('Station ST9 is not on the queue board.'), findsOneWidget);
    });
  });
}
