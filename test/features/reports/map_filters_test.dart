import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/widgets/report_export.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<void> _openTable(WidgetTester t) async {
  t.view.physicalSize = const Size(1536, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    IntakeQueueApp(
      key: UniqueKey(),
      session: FakeSession(staffSession(StaffRole.admin)),
      reports: const SampleReportsSource(),
    ),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.reportsMap);
  await t.pumpAndSettle();
  await t.tap(find.text('Table'));
  await t.pumpAndSettle();
}

DataTable _table(WidgetTester t) => t.widget<DataTable>(find.byType(DataTable));

void main() {
  tearDown(() => debugCsvSaver = null);

  testWidgets('the table can be limited to one barangay, and the file says which', (t) async {
    List<List<Object?>>? rows;
    debugCsvSaver = (_, r) {
      rows = r;
      return true;
    };
    await _openTable(t);
    expect(find.text('Zone 1'), findsWidgets);
    expect(find.text('Zone 2'), findsWidgets);

    await t.tap(find.widgetWithText(DropdownMenuFormField<String>, 'Barangay'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(MenuItemButton, 'Zone 1'));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Zone 2')), findsNothing);
    expect(_table(t).rows.length, 1);

    await t.tap(find.widgetWithText(OutlinedButton, 'Export CSV'));
    await t.pumpAndSettle();
    expect(rows, contains(orderedEquals(['Barangay', 'Zone 1'])));
    final table = rows!.skipWhile((r) => r.firstOrNull != 'Barangay' || r.length < 3).toList();
    expect(table.length, 2, reason: 'the header and one barangay');
    expect(table[1].first, 'Zone 1');
  });

  testWidgets('services can be picked: the table keeps only those columns, and Show all brings them back', (t) async {
    await _openTable(t);
    final all = _table(t).columns.length;
    expect(all, greaterThan(3));

    await t.tap(find.textContaining('Services: All services'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).at(0));
    await t.tap(find.byType(CheckboxListTile).at(1));
    await t.tap(find.text('Apply'));
    await t.pumpAndSettle();
    expect(find.textContaining('Services: 2 of'), findsOneWidget);
    // Barangay, the two services and the total.
    expect(_table(t).columns.length, 4);

    await t.tap(find.textContaining('Services: 2 of'));
    await t.pumpAndSettle();
    await t.tap(find.text('Show all services'));
    await t.tap(find.text('Apply'));
    await t.pumpAndSettle();
    expect(_table(t).columns.length, all);
  });

  testWidgets('one service picked: no total column, and its name is in the label', (t) async {
    await _openTable(t);
    await t.tap(find.textContaining('Services: All services'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).at(0));
    await t.tap(find.text('Apply'));
    await t.pumpAndSettle();
    expect(_table(t).columns.length, 2);
    expect(find.textContaining('Services: 1 of'), findsNothing);
  });
}
