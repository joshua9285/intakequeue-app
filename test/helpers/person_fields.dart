import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/features/patient/widgets/person_fields.dart';
import 'package:material_ui/material_ui.dart';

/// Fills the patient birthdate (month, day, year) from a date written as YYYY-MM-DD. The parts are typed as given,
/// so an impossible date such as 1990-02-31 can be tried too.
Future<void> enterBirthdate(WidgetTester t, String yyyyMmDd) async {
  final [year, month, day] = yyyyMmDd.split('-');
  final field = find.byType(BirthdateField);
  await t.ensureVisible(field);
  await t.tap(find.descendant(of: field, matching: find.text('Month')).first);
  await t.pumpAndSettle();
  await t.tap(find.text(BirthdateField.months[int.parse(month) - 1]).last);
  await t.pumpAndSettle();
  await t.enterText(find.descendant(of: field, matching: find.widgetWithText(TextField, 'Day')), '${int.parse(day)}');
  await t.enterText(find.descendant(of: field, matching: find.widgetWithText(TextField, 'Year')), year);
  await t.pumpAndSettle();
}

/// Chooses Female or Male.
Future<void> chooseSex(WidgetTester t, String label) async {
  final choice = find.descendant(of: find.byType(SexChoice), matching: find.text(label));
  await t.ensureVisible(choice);
  await t.tap(choice);
  await t.pumpAndSettle();
}
