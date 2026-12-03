import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/data_requests/copy_of_record.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// "Copy of my data" (RA 10173, right of access): the admin can show the record and copy it.
void main() {
  test('the copy lists what the admin can read, in words, and leaves out empty values and clinical data', () {
    final copy = buildCopyOfRecord(
      patient: {
        'patient_no': 'P-0003',
        'first_name': 'Ana',
        'last_name': 'Reyes',
        'birthdate': '1988-09-14',
        'sex': 'F',
        'barangay_psgc10': '0403415001',
        'email': null,
        'contact_number': '09170000000',
        'account_user_id': 'secret-internal-id',
      },
      appointments: [
        {
          'appointment_date': '2026-12-01',
          'starts_at': '09:00:00',
          'service_id': 'SV01',
          'status': 'booked',
          'reference_no': 'ABC123',
        },
      ],
      visits: [
        {'visit_date': '2026-11-20', 'queue_label': 'A-004', 'status': 'completed'},
      ],
      consents: [
        {
          'consent_type': 'data_privacy',
          'is_granted': true,
          'consented_at': '2026-11-01T02:00:00Z',
          'granted_by_name': 'Ana Reyes',
        },
      ],
      serviceNames: {'SV01': 'Consultation'},
      barangayNames: {'0403415001': 'Zone 1'},
      preparedAt: DateTime(2026, 12, 3),
    );
    final text = copy.asText;
    expect(copy.personal, contains(('Email', null)), reason: 'the form shows an empty cell as Not given');
    expect(text, contains('Name: Ana Reyes'));
    expect(text, contains('Birthdate: 14 Sep 1988'));
    expect(text, contains('Barangay: Zone 1'));
    expect(text, contains('Sex: Female'));
    expect(
      text,
      contains('Date: 1 Dec 2026 · Time: 9:00 AM · Service: Consultation · Status: Booked · Reference: ABC123'),
    );
    expect(text, contains('Date: 20 Nov 2026 · Queue number: A-004 · Status: Completed'));
    expect(text, contains('Consent: Data privacy · Answer: Given 1 Nov 2026 · Given by: Ana Reyes'));
    expect(text, isNot(contains('Email')), reason: 'empty values are left out');
    expect(text, isNot(contains('secret-internal-id')), reason: 'no internal ids');
    expect(text, isNot(contains('0403415001')), reason: 'no codes, only names');
    expect(text, contains('Clinical records'));
  });

  testWidgets('a verified copy request shows View copy, which opens the record and can be copied', (t) async {
    t.view.physicalSize = const Size(1400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final source = SampleAdminSource();
    await source.update(
      'data_privacy_requests',
      {'id': 1},
      {'request_type': 'copy_of_data', 'status': 'identity_verified'},
    );
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await t.pumpWidget(
      IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), admin: source),
    );
    await t.pumpAndSettle();
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.adminDataRequests);
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(OutlinedButton, 'View copy'));
    await t.pumpAndSettle();
    expect(find.text('Copy of the record'), findsOneWidget);
    expect(find.textContaining('Ana Reyes'), findsWidgets);
    expect(find.text('1. Personal information'), findsOneWidget);
    expect(find.text('None recorded.'), findsWidgets);
    await t.tap(find.text('Copy to clipboard'));
    await t.pumpAndSettle();
    expect(copied, contains('COPY OF PERSONAL DATA'));
    expect(copied, contains('Ana Reyes'));
  });
}
