import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/features/display/display_board.dart';
import 'package:intakequeue_app/features/display/display_screen.dart';
import 'package:material_ui/material_ui.dart';

/// A source the test controls: push boards or errors by hand.
class _ManualSource implements DisplaySource {
  final controller = StreamController<DisplayBoard>.broadcast();
  final watched = <String>[];

  @override
  bool get isSample => false;

  @override
  Future<List<DisplayStation>> stations() async => const [];

  @override
  Stream<DisplayBoard> watch(String stationId) {
    watched.add(stationId);
    return controller.stream;
  }
}

void main() {
  Future<_ManualSource> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = _ManualSource();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.display,
        home: Scaffold(
          body: DisplayScreen(stationId: 'ST3', source: source),
        ),
      ),
    );
    return source;
  }

  const board = DisplayBoard(
    stationName: 'Consultation',
    calling: [BoardNumber('A-012')],
    inService: [BoardNumber('A-011')],
    next: [BoardNumber('A-013'), BoardNumber('A-020', isPriority: true)],
    waitingCount: 9,
  );

  testWidgets('shows the called number, the next numbers and how many more are waiting', (tester) async {
    final source = await show(tester);
    source.controller.add(board);
    await tester.pump();

    expect(find.text('Consultation'), findsOneWidget);
    expect(find.text('A-012'), findsOneWidget);
    expect(find.text('A-011'), findsOneWidget);
    expect(find.text('A-013'), findsOneWidget);
    expect(find.text('Priority'), findsOneWidget);
    expect(find.text('+ 7 more waiting'), findsOneWidget);
    expect(find.text('Sample numbers'), findsNothing);
  });

  testWidgets('a paused station says so', (tester) async {
    final source = await show(tester);
    source.controller.add(const DisplayBoard(stationName: 'Consultation', isPaused: true));
    await tester.pump();

    expect(find.textContaining('paused'), findsOneWidget);
    expect(find.text('No number called yet'), findsOneWidget);
    expect(find.text('No one waiting'), findsOneWidget);
  });

  testWidgets('a dropped connection shows Offline but keeps the last numbers', (tester) async {
    final source = await show(tester);
    source.controller.add(board);
    await tester.pump();
    source.controller.addError(Exception('connection lost'));
    await tester.pump();

    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('A-012'), findsOneWidget);

    source.controller.add(board);
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsNothing);
  });

  testWidgets('switching to another station listens to that station', (tester) async {
    final source = await show(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.display,
        home: Scaffold(
          body: DisplayScreen(stationId: 'ST1', source: source),
        ),
      ),
    );
    expect(source.watched, ['ST3', 'ST1']);
  });
}
