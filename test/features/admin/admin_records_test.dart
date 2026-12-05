import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/simulated_data/simulated_data_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<SampleAdminSource> open(WidgetTester t, String route, {SampleAdminSource? using}) async {
  t.view.physicalSize = const Size(1400, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final source = using ?? SampleAdminSource();
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), admin: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
  await t.pumpAndSettle();
  return source;
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.tap(f.first);
  await t.pumpAndSettle();
}

Finder button(String label) => find.widgetWithText(FilledButton, label);

/// Sample data where adding many rows fails part-way, as when the connection drops.
class _CountsFail extends SampleAdminSource {
  @override
  Future<void> insertAll(String table, List<DbRow> values) async =>
      throw const AdminException('The change could not be saved.');
}

/// Sample data where reading one table fails, as when the connection drops.
class _Failing extends SampleAdminSource {
  _Failing(this.table);
  final String table;
  bool fail = true;

  @override
  Future<List<DbRow>> rows(
    String table, {
    List<String> orderBy = const [],
    bool descending = false,
    int? limit,
    DbRow equals = const {},
    (String, List<Object>)? oneOf,
    (List<String>, String)? search,
    (String, Object?, Object?)? between,
  }) {
    if (fail && table == this.table) throw const AdminException('This could not be loaded.');
    return super.rows(
      table,
      orderBy: orderBy,
      descending: descending,
      limit: limit,
      equals: equals,
      oneOf: oneOf,
      search: search,
      between: between,
    );
  }
}

/// Sample data where the patient rows come back empty, as for a record just merged or anonymized.
class _NoPatientRows extends SampleAdminSource {
  @override
  Future<List<DbRow>> rows(
    String table, {
    List<String> orderBy = const [],
    bool descending = false,
    int? limit,
    DbRow equals = const {},
    (String, List<Object>)? oneOf,
    (List<String>, String)? search,
    (String, Object?, Object?)? between,
  }) async {
    if (table == 'patients') return [];
    return super.rows(
      table,
      orderBy: orderBy,
      descending: descending,
      limit: limit,
      equals: equals,
      oneOf: oneOf,
      search: search,
      between: between,
    );
  }
}

/// Sample data where saving fails, as when the connection drops: every update and insert, or only the
/// [nth] update. Set [fail] to false to let saves through again.
class _SavesFail extends SampleAdminSource {
  _SavesFail({this.nth});
  final int? nth;
  bool fail = true;
  int updates = 0;

  void _check() {
    if (fail && (nth == null || updates == nth)) throw const AdminException('Sample failure: not saved.');
  }

  @override
  Future<void> update(String table, DbRow key, DbRow values) async {
    updates++;
    _check();
    return super.update(table, key, values);
  }

  @override
  Future<void> insert(String table, DbRow values) async {
    if (nth == null) _check();
    return super.insert(table, values);
  }
}

/// Sample data where an update waits until [done] is completed, to see the page while it saves.
class _SlowSaves extends SampleAdminSource {
  final done = Completer<void>();

  @override
  Future<void> update(String table, DbRow key, DbRow values) async {
    await done.future;
    return super.update(table, key, values);
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader('Familjen')..addFont(rootBundle.load('assets/fonts/FamiljenGrotesk.ttf'))).load();
    await (FontLoader('Atkinson')
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')))
        .load();
  });

  testWidgets('Admin home counts what needs attention and links to the pages', (t) async {
    await open(t, Routes.admin);
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.text('Possible duplicate patient records'), findsOneWidget);
    expect(find.text('Simulated datasets'), findsWidgets);
    // The side menu lists every page, so home repeats none of them: the Records pages are one tap away under
    // Records at the left, and the two with work waiting are also in Needs attention.
    expect(find.text('Admin pages'), findsNothing);
    expect(find.text('Audit log'), findsNothing);
    expect(find.text('Records'), findsOneWidget);
  });

  testWidgets('on a phone, where the menu is a drawer, Admin home links to every admin page', (t) async {
    await open(t, Routes.admin);
    t.view.physicalSize = const Size(400, 2400);
    await t.pumpAndSettle();
    expect(find.text('Admin pages'), findsOneWidget);
    expect(find.text('Audit log'), findsOneWidget);
  });

  testWidgets('bookings marked Please reschedule: home counts upcoming ones and Schedules lists them', (t) async {
    await open(t, Routes.admin);
    // Sample: two upcoming flagged bookings; a past one and a cancelled one are not counted.
    final item = find.widgetWithText(ListTile, 'Bookings to reschedule, patient not called yet');
    expect(find.descendant(of: item, matching: find.text('2')), findsOneWidget);
    await tap(t, item);
    expect(find.text('Bookings to reschedule (2)'), findsOneWidget);
    expect(find.text('P-0003 · Ana Reyes'), findsOneWidget);
    expect(find.text('No doctor that morning'), findsOneWidget);
    expect(find.textContaining('P-0002'), findsNothing);
  });

  testWidgets('staff accounts run on sample data, grouped, and the admin cannot lock themself out', (t) async {
    final source = await open(t, Routes.adminStaff);
    expect(find.text('Sample data · nothing is saved'), findsOneWidget);
    expect(find.text('Waiting for approval (1)'), findsOneWidget);
    expect(find.text('Active (3)'), findsOneWidget);
    expect(find.text('Deactivated (1)'), findsOneWidget);
    expect(find.text('Sample Admin (you)'), findsOneWidget);
    // Four approved accounts have Change role; only three can be deactivated or reactivated: not your own.
    expect(find.widgetWithText(OutlinedButton, 'Change role'), findsNWidgets(4));
    expect(find.widgetWithText(OutlinedButton, 'Deactivate'), findsNWidgets(2));

    // Taking away your own admin role asks first; Cancel keeps it.
    await tap(t, find.widgetWithText(OutlinedButton, 'Change role'));
    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Front desk').last);
    await tap(t, button('Save role'));
    expect(find.text('Remove your own admin access?'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel').last);
    // The role dialog is still open, as chosen; Cancel closes it.
    expect(find.text('Change role of Sample Admin'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));
    final me = (await source.rows('staff_profiles')).firstWhere((p) => p['user_id'] == 'sample-admin');
    expect(me['role'], 'admin');

    // No role is chosen for the admin; health staff get their stations in the same dialog.
    await tap(t, button('Approve'));
    expect(t.widget<FilledButton>(button('Approve account')).onPressed, isNull);
    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Health staff').last);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Consultation'));
    await tap(t, button('Approve account'));
    final nurse = (await source.rows('staff_profiles')).firstWhere((p) => p['user_id'] == 'u-new');
    expect(
      (nurse['approval_status'], nurse['role'], nurse['reviewed_by']),
      ('approved', 'health_staff', 'sample-admin'),
    );
    final posts = await source.rows('staff_station_assignments', equals: {'staff_id': 'u-new'});
    expect(posts.single['station_id'], 'ST3');
    expect(find.text('Waiting for approval (0)'), findsOneWidget);
  });

  testWidgets('a reason form that fails to save stays open with the reason, and saves on the next try', (t) async {
    final source = _SavesFail();
    await open(t, Routes.adminStaff, using: source);
    await tap(t, find.widgetWithText(OutlinedButton, 'Decline'));
    expect(find.text('Decline Sample Nurse'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Reason *'), 'Not RHU staff');
    await tap(t, button('Decline account'));
    expect(find.text('Sample failure: not saved.'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Not RHU staff'), findsOneWidget);

    source.fail = false;
    await tap(t, button('Decline account'));
    expect(find.text('Decline Sample Nurse'), findsNothing);
    final rejected = (await source.rows('staff_profiles')).firstWhere((p) => p['user_id'] == 'u-new');
    expect(rejected['approval_status'], 'rejected');
  });

  testWidgets('an approval that fails to save keeps the dialog and the role that was picked', (t) async {
    final source = _SavesFail();
    await open(t, Routes.adminStaff, using: source);
    await tap(t, button('Approve'));
    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Front desk').last);
    await tap(t, button('Approve account'));
    expect(find.text('Sample failure: not saved.'), findsOneWidget);
    expect(t.widget<FilledButton>(button('Approve account')).onPressed, isNotNull);

    source.fail = false;
    await tap(t, button('Approve account'));
    expect(find.text('Waiting for approval (0)'), findsOneWidget);
  });

  testWidgets('a declined privacy request keeps its typed reason when the save fails', (t) async {
    await open(t, Routes.adminDataRequests, using: _SavesFail());
    await tap(t, find.widgetWithText(OutlinedButton, 'Decline with a note'));
    await t.enterText(find.widgetWithText(TextFormField, 'Reason *'), 'Could not confirm identity');
    await tap(t, button('Decline'));
    expect(find.text('Sample failure: not saved.'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Could not confirm identity'), findsOneWidget);
  });

  testWidgets('while a link saves, both buttons of every pair are off and the page says Saving', (t) async {
    final source = _SlowSaves();
    await open(t, Routes.adminDuplicates, using: source);
    await tap(t, button('Same person: link under one patient ID'));
    await t.tap(button('Keep P-0001 (suggested)'));
    await t.pump();
    await t.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(t.widget<FilledButton>(button('Same person: link under one patient ID')).onPressed, isNull);
    expect(
      t.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Different people: clear the flag')).onPressed,
      isNull,
    );
    source.done.complete();
    await t.pumpAndSettle();
    expect((await source.rows('patient_duplicate_flags')).single['status'], 'linked');
    expect(find.text('Saving…'), findsNothing);
  });

  testWidgets('a step move that fails part-way puts both steps back', (t) async {
    // The second of the three saves fails: Vital Signs is then on step 901 until it is put back.
    final source = _SavesFail(nth: 2);
    await open(t, Routes.adminServices, using: source);
    await tap(t, find.byTooltip('Move Vital Signs down'));
    expect(find.textContaining('Not moved.'), findsOneWidget);
    final route = await source.rows('service_stations', equals: {'service_id': 'SV01'}, orderBy: const ['step_order']);
    expect(
      [for (final r in route) (r['station_id'], r['step_order'])],
      [('ST1', 1), ('ST2', 2), ('ST3', 3), ('ST4', 4)],
    );
  });

  testWidgets('the diagnosis tick and stations show only for Health staff, who need a station', (t) async {
    await open(t, Routes.adminStaff);
    // Sample Clerk is Front desk: no diagnosis tick.
    await tap(t, find.widgetWithText(OutlinedButton, 'Change role').at(2));
    expect(find.text('Change role of Sample Clerk'), findsOneWidget);
    expect(find.text('May enter diagnosis categories'), findsNothing);

    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Health staff').last);
    expect(find.text('May enter diagnosis categories'), findsOneWidget);
    expect(find.text('Pick at least one station, so their queue page is not empty.'), findsOneWidget);
    expect(t.widget<FilledButton>(button('Save role')).onPressed, isNull);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Vital Signs'));
    expect(t.widget<FilledButton>(button('Save role')).onPressed, isNotNull);
  });

  testWidgets('a Correct my data request opens that patient on Patient records, and the record links to its log', (
    t,
  ) async {
    final source = SampleAdminSource();
    await source.insert('data_privacy_requests', {
      'id': 3,
      'patient_id': 1,
      'request_type': 'correct_data',
      'status': 'identity_verified',
      'requested_by_name': 'Sample Cruz',
      'requested_by_relationship': 'Parent',
      'requested_at': '2026-12-02T03:00:00Z',
    });
    await open(t, Routes.adminDataRequests, using: source);
    await tap(t, find.widgetWithText(FilledButton, 'Open patient record'));
    expect(find.widgetWithText(TextField, 'P-0001'), findsOneWidget);
    expect(find.text('Visit history'), findsOneWidget);

    await tap(t, find.text('See who changed this record (audit log)'));
    expect(find.widgetWithText(TextField, 'P-0001'), findsOneWidget);
    expect(find.textContaining('P-0001'), findsWidgets);
    expect(find.text('Clear filters'), findsOneWidget);
  });

  testWidgets('a rejected staff account can be approved after all', (t) async {
    final source = await open(t, Routes.adminStaff);
    expect(find.text('Declined (1)'), findsOneWidget);
    await tap(t, find.widgetWithText(OutlinedButton, 'Approve after all'));
    expect(find.text('Approve Sample Aide after all'), findsOneWidget);
    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Front desk').last);
    await tap(t, button('Approve account'));
    final aide = (await source.rows('staff_profiles')).firstWhere((p) => p['user_id'] == 'u-rej');
    expect((aide['approval_status'], aide['role']), ('approved', 'front_desk'));
    expect(find.text('Declined (1)'), findsNothing);
  });

  testWidgets('duplicates: two records side by side; "different people" clears the flag and keeps both', (t) async {
    final source = await open(t, Routes.adminDuplicates);
    expect(find.text('Patient no.'), findsNWidgets(2));
    await tap(t, find.widgetWithText(OutlinedButton, 'Different people: clear the flag'));
    await tap(t, button('Clear the flag'));
    final flag = (await source.rows('patient_duplicate_flags')).single;
    expect(flag['status'], 'different_people');
    expect(flag['reviewed_by'], 'sample-admin');
    expect((await source.rows('patients')).length, 3);
    expect(find.text('No possible duplicates are waiting for review.'), findsOneWidget);
  });

  testWidgets('duplicates: on a tie of visits the older record is suggested, whichever way the flag points', (t) async {
    final source = SampleAdminSource();
    // The flag names the newer record (2) first; both records have one visit.
    await source.update('patient_duplicate_flags', {'id': 1}, {'patient_id': 2, 'possible_match_id': 1});
    await open(t, Routes.adminDuplicates, using: source);
    await tap(t, button('Same person: link under one patient ID'));
    expect(find.widgetWithText(FilledButton, 'Keep P-0001 (suggested)'), findsOneWidget);
  });

  testWidgets('duplicates: linking keeps one record and links the other, nothing is deleted', (t) async {
    final source = await open(t, Routes.adminDuplicates);
    // Contact numbers match; the barangays do not, so they are marked.
    expect(find.text('Zone 1 (differs)'), findsOneWidget);
    await tap(t, button('Same person: link under one patient ID'));
    // Both records have one visit, so the older one is suggested.
    expect(find.textContaining('there is no undo on this page'), findsOneWidget);
    await tap(t, button('Keep P-0001 (suggested)'));
    final patients = await source.rows('patients');
    expect(patients.length, 3);
    expect(patients.firstWhere((p) => p['id'] == 2)['merged_into_patient_id'], 1);
    expect((await source.rows('patient_duplicate_flags')).single['status'], 'linked');
  });

  testWidgets('privacy request: identity is verified, with the kind of ID, before it can be completed', (t) async {
    final source = await open(t, Routes.adminDataRequests);
    expect(find.text('Complete request'), findsNothing);
    await tap(t, button('Verify identity'));
    await tap(t, button('Identity verified'));
    expect(find.text('ID that was checked: choose one'), findsOneWidget);
    await tap(t, find.byType(DropdownMenuFormField<String>));
    await tap(t, find.text('PhilHealth ID').last);
    await tap(t, button('Identity verified'));
    final request = (await source.rows('data_privacy_requests')).firstWhere((r) => r['id'] == 1);
    expect(request['status'], 'identity_verified');
    expect(request['notes'], 'Identity checked: PhilHealth ID.');
    await tap(t, button('Complete request'));
    await t.enterText(find.widgetWithText(TextFormField, 'Note (optional)'), 'Done at the desk.');
    await tap(t, button('Complete request').last);
    expect(source.calls.single.$1, 'complete_privacy_request');
    expect(source.calls.single.$2['p_request_id'], 1);
    // The identity check stays in the note.
    expect(source.calls.single.$2['p_notes'], 'Identity checked: PhilHealth ID. Done at the desk.');
  });

  testWidgets('privacy request: erasing names the patient and stays locked until the patient number is typed', (
    t,
  ) async {
    final source = await open(t, Routes.adminDataRequests);
    await tap(t, find.text('Delete personal details…'));
    expect(find.text('Delete the personal details of Juan Cruz (P-0002)?'), findsOneWidget);
    expect(find.text('This cannot be undone.'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>();
    expect(focused?.decoration?.labelText, 'Type the patient number to confirm', reason: 'the confirm field has focus');
    final erase = find.widgetWithText(FilledButton, 'Delete personal details');
    expect(t.widget<FilledButton>(erase).onPressed, isNull);
    await t.enterText(find.widgetWithText(TextField, 'Type the patient number to confirm'), 'P-0001');
    await t.pump();
    expect(t.widget<FilledButton>(erase).onPressed, isNull, reason: 'another patient number');
    await t.enterText(find.widgetWithText(TextField, 'Type the patient number to confirm'), 'p-0002');
    await t.pump();
    // Enter never erases, and Esc asks first because something was typed.
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(source.calls, isEmpty);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));
    await tap(t, erase);
    expect(source.calls.single.$1, 'complete_privacy_request');
    expect(source.calls.single.$2, {'p_request_id': 2, 'p_notes': 'Identity checked: PhilHealth ID.'});
  });

  testWidgets('privacy request: erasing never opens when the patient number is unknown', (t) async {
    final source = await open(t, Routes.adminDataRequests, using: _NoPatientRows());
    await tap(t, find.text('Delete personal details…'));
    expect(find.text('This cannot be undone.'), findsNothing, reason: 'no dialog without a number to type');
    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(source.calls, isEmpty);
  });

  testWidgets('audit log shows entries and hides clinical values', (t) async {
    await open(t, Routes.adminAuditLog);
    // The setting has the name Settings gives it.
    expect(find.text('Changed · System setting: Booking window'), findsOneWidget);
    await tap(t, find.text('Changed · System setting: Booking window'));
    for (final w in ['Setting value', 'Before', 'After', '30', '45']) {
      expect(find.text(w), findsOneWidget);
    }
    expect(find.textContaining('{'), findsNothing, reason: 'words, not code');
    await tap(t, find.textContaining('Added · Consultation'));
    expect(find.textContaining('not shown to the admin'), findsOneWidget);
    // The entry names the patient by the number staff see, not the internal id.
    expect(find.text('P-0003'), findsOneWidget);
  });

  testWidgets('audit log filters by the patient number staff see, and says when there is no such patient', (t) async {
    await open(t, Routes.adminAuditLog);
    expect(find.text('2 entries'), findsOneWidget);
    final field = find.widgetWithText(TextField, 'Patient no.');

    // A number no patient has: say so, never fall back to every entry.
    await t.enterText(field, 'P-9999');
    await tap(t, button('Apply'));
    expect(find.text('No patient has the number P-9999. Check it on Patient records.'), findsOneWidget);
    // The entries already shown stay; only the message says the new filter was not applied.
    expect(find.text('2 entries'), findsOneWidget);

    // Small letters are fine; the count names the filter.
    await t.enterText(field, 'p-0003');
    await tap(t, button('Apply'));
    expect(find.text('1 entry · P-0003'), findsOneWidget);
    expect(find.textContaining('Added · Consultation'), findsOneWidget);
    expect(find.textContaining('System setting'), findsNothing);

    // The entry names the patient by number, not an internal record number.
    expect(find.text('Added · Consultation · P-0003'), findsOneWidget);

    await tap(t, find.widgetWithText(TextButton, 'Clear filters'));
    expect(find.text('2 entries'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'P-0003'), findsNothing);
  });

  testWidgets('audit log: every filter waits for Apply, and dates limit the range', (t) async {
    await open(t, Routes.adminAuditLog);
    // Picking a record type alone changes nothing until Apply.
    await tap(t, find.widgetWithText(DropdownMenuFormField<String?>, 'Where'));
    await tap(t, find.text('Clinical entries (health staff)').last);
    expect(find.text('2 entries'), findsOneWidget);
    await tap(t, button('Apply'));
    expect(find.text('1 entry · Clinical entries (health staff)'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Clear filters'));
    // The box shows the cleared choice again, not the old one.
    final where = find.descendant(
      of: find.widgetWithText(DropdownMenuFormField<String?>, 'Where'),
      matching: find.byType(TextField),
    );
    expect(t.widget<TextField>(where).controller?.text, 'Every page');

    // Both sample entries are on 1 Dec 2026.
    await t.enterText(find.widgetWithText(TextField, 'To'), '2026-11-30');
    await tap(t, button('Apply'));
    expect(find.text('No entries match: to 30 Nov 2026.'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'From'), '2026-12-05');
    await tap(t, button('Apply'));
    expect(find.text('The To date cannot be before the From date.'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'To'), '');
    await t.enterText(find.widgetWithText(TextField, 'From'), '2026-12-01');
    await tap(t, button('Apply'));
    expect(find.text('2 entries · from 1 Dec 2026'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'From'), 'yesterday');
    await tap(t, button('Apply'));
    expect(find.text('Use dates like 2026-12-25, or pick them with the calendar.'), findsOneWidget);
  });

  testWidgets('patient records: a failed visit history says so, never "No visits yet"', (t) async {
    final source = _Failing('visits');
    await open(t, Routes.adminPatients, using: source);
    await t.enterText(find.widgetWithText(TextField, 'Name or patient number'), 'reyes');
    await tap(t, find.widgetWithText(FilledButton, 'Search'));
    await tap(t, find.text('Ana Reyes'));
    expect(find.text('The visit history could not be loaded.'), findsOneWidget);
    expect(find.text('No visits yet.'), findsNothing);
    source.fail = false;
    await tap(t, find.text('Try again'));
    expect(find.text('The visit history could not be loaded.'), findsNothing);
  });

  testWidgets('patient records: search, see visits, correct basic information', (t) async {
    final source = await open(t, Routes.adminPatients);
    await t.enterText(find.widgetWithText(TextField, 'Name or patient number'), 'reyes');
    await tap(t, find.widgetWithText(FilledButton, 'Search'));
    expect(find.text('Ana Reyes'), findsOneWidget);
    await tap(t, find.text('Ana Reyes'));
    expect(find.text('Visit history'), findsOneWidget);
    await tap(t, button('Correct information'));
    await t.enterText(find.widgetWithText(TextFormField, 'First name *'), 'Anna');
    await tap(t, button('Save'));
    expect((await source.rows('patients')).firstWhere((p) => p['id'] == 3)['first_name'], 'Anna');
  });

  testWidgets('patient records: a temporary password is given only after the ID check, and shown once', (t) async {
    final source = await open(t, Routes.adminPatients);
    await t.enterText(find.widgetWithText(TextField, 'Name or patient number'), 'r');
    await tap(t, find.widgetWithText(FilledButton, 'Search'));
    // Juan's records have no login of their own: no button.
    await tap(t, find.text('Juan Cruz'));
    expect(find.text('Give a temporary password'), findsNothing);
    await tap(t, find.text('Ana Reyes'));
    await tap(t, find.widgetWithText(OutlinedButton, 'Give a temporary password'));
    expect(find.text('Give a temporary password?'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));
    expect(source.calls.where((c) => c.$1 == 'patient-password'), isEmpty);
    await tap(t, find.widgetWithText(OutlinedButton, 'Give a temporary password'));
    await tap(t, button('I checked the ID'));
    expect(find.text('samplepw2468'), findsOneWidget);
    expect(source.calls.last.$1, 'patient-password');
    expect(source.calls.last.$2, {'patient_id': 3});
    await tap(t, button('Done'));
    expect(find.text('samplepw2468'), findsNothing);
  });

  group('simulated data file check', () {
    final barangays = {'Zone 1': '0403415001'};
    final categories = {'Dengue': 'M02'};

    test('good rows pass', () {
      final c = checkWeeklyCsv(
        'barangay,category,year,week,cases\nZone 1,Dengue,2026,12,3\n',
        barangays: barangays,
        categories: categories,
      );
      expect(c.problems, isEmpty);
      expect(c.good.single['morbidity_id'], 'M02');
      expect(c.good.single['cases'], 3);
    });

    test('bad rows are listed with their line number', () {
      final c = checkWeeklyCsv(
        'barangay,category,year,week,cases\nZone 9,Dengue,2026,12,3\nZone 1,Flu,2026,12,3\nZone 1,Dengue,2026,60,3\nZone 1,Dengue,2026,12,-1\n',
        barangays: barangays,
        categories: categories,
      );
      expect(c.good, isEmpty);
      expect(c.problems.length, 4);
      expect(c.problems.first, startsWith('Line 2'));
    });

    test('wrong columns are refused', () {
      final c = checkWeeklyCsv('a,b,c\n1,2,3', barangays: barangays, categories: categories);
      expect(c.problems.single, contains('barangay, category, year, week and cases'));
    });

    test('rows copied from a spreadsheet (tabs) are read like commas', () {
      final c = checkWeeklyCsv(
        'barangay\tcategory\tyear\tweek\tcases\t\nZone 1\tDengue\t2026\t12\t3\t',
        barangays: barangays,
        categories: categories,
      );
      expect(c.problems, isEmpty);
      expect(c.good.length, 1);
    });

    test('the same barangay, category and week twice is refused', () {
      final c = checkWeeklyCsv(
        'barangay,category,year,week,cases\nZone 1,Dengue,2026,12,3\nZone 1,Dengue,2026,12,4',
        barangays: barangays,
        categories: categories,
      );
      expect(c.problems.single, contains('already in the file'));
    });
  });

  Future<void> pasteCounts(WidgetTester t) async {
    await t.enterText(find.widgetWithText(TextField, 'Dataset name *'), 'Test weeks');
    await t.enterText(
      find.widgetWithText(TextField, 'Weekly counts (CSV text)'),
      'barangay,category,year,week,cases\nZone 1,Dengue,2026,12,3\nSan Jose,Dengue,2026,12,1',
    );
    // Save is off until the rows are checked, and says so.
    expect(find.text('Save turns on after Check the rows finds every row valid.'), findsOneWidget);
    await tap(t, find.widgetWithText(OutlinedButton, 'Check the rows'));
    await tap(t, button('Save as simulated dataset'));
  }

  testWidgets('pasted weekly counts are saved, and only then switched on', (t) async {
    final source = await open(t, Routes.adminSimulatedData);
    expect(find.text('Paste weekly counts'), findsOneWidget);
    await pasteCounts(t);
    final set = (await source.rows('simulated_datasets')).firstWhere((d) => d['name'] == 'Test weeks');
    expect(set['is_active'], isTrue);
    expect((await source.rows('simulated_weekly_counts', equals: {'dataset_id': set['id']})).length, 2);
  });

  testWidgets('if the counts fail to save, no empty dataset is left in use', (t) async {
    final source = await open(t, Routes.adminSimulatedData, using: _CountsFail());
    await pasteCounts(t);
    expect((await source.rows('simulated_datasets')).where((d) => d['name'] == 'Test weeks'), isEmpty);
    expect(find.textContaining('Nothing was added to the prediction panel.'), findsOneWidget);
  });

  testWidgets('simulated data page labels datasets as simulated', (t) async {
    await open(t, Routes.adminSimulatedData);
    expect(find.text('Sample weeks 2026 (simulated)'), findsOneWidget);
    expect(find.textContaining('not a diagnosis'), findsWidgets);
  });
}
