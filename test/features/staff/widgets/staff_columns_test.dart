import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/features/staff/widgets/staff_columns.dart';
import 'package:material_ui/material_ui.dart';

const _waiting = StaffWaiting(icon: Icons.history, title: 'Next', message: 'Comes here');

Future<void> _pump(WidgetTester tester, double width, StaffColumns columns) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: columns)),
    ),
  );
}

void main() {
  testWidgets('wide: the two steps sit side by side', (tester) async {
    await _pump(tester, 1400, const StaffColumns(main: [Text('Left')], side: [Text('Right')]));
    final left = tester.getTopLeft(find.text('Left'));
    final right = tester.getTopLeft(find.text('Right'));
    expect(right.dx, greaterThan(left.dx + 600));
    expect(right.dy, left.dy);
  });

  testWidgets('wide: the empty right column says what comes there', (tester) async {
    await _pump(tester, 1400, const StaffColumns(main: [Text('Left')], waiting: _waiting));
    expect(find.text('Comes here'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Next')).dx, greaterThan(600));
  });

  testWidgets('narrow: one column, main first, no waiting note', (tester) async {
    await _pump(tester, 800, const StaffColumns(main: [Text('Left')], side: [Text('Right')], waiting: _waiting));
    expect(tester.getTopLeft(find.text('Right')).dy, greaterThan(tester.getTopLeft(find.text('Left')).dy));
    expect(tester.getTopLeft(find.text('Right')).dx, tester.getTopLeft(find.text('Left')).dx);
    await _pump(tester, 800, const StaffColumns(main: [Text('Left')], waiting: _waiting));
    expect(find.text('Comes here'), findsNothing);
  });

  testWidgets('never wider than the cap', (tester) async {
    await _pump(tester, 2400, const StaffColumns(main: [SizedBox(height: 10, child: Placeholder())]));
    expect(tester.getSize(find.byType(Placeholder)).width, StaffColumns.maxWidth);
  });
}
