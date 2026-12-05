import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/features/admin/audit_log/audit_words.dart';

/// The audit log in words: no table names, column names or codes on screen.
void main() {
  const admin = '8f6bd118-c1a9-4caa-8abc-3a29b1ca4924';
  const names = AuditNames(people: {admin: 'Sample Admin'}, services: {'S01': 'General consultation'});

  test('a change lists only what is different, in words', () {
    final rows = changeRows(
      {'id': 2, 'status': 'received', 'notes': 'for testing', 'identity_verified_by': null, 'updated_at': 'a'},
      {
        'id': 2,
        'status': 'identity_verified',
        'notes': 'for testing',
        'identity_verified_by': admin,
        'updated_at': 'b',
      },
      names,
    );
    expect(rows, [
      ['Status', 'Received', 'Identity verified'],
      ['Identity verified by', 'Empty', 'Sample Admin'],
    ]);
  });

  test('tables, fields and record numbers', () {
    expect(tableWords('data_privacy_requests'), 'Data privacy request');
    expect(tableWords('some_new_table'), 'Some new table');
    expect(fieldWords('patient_no'), 'Patient number');
    expect(fieldWords('is_active'), 'Active');
    expect(fieldWords('barangay_psgc10'), 'Barangay');
    expect(fieldWords('appointment_id'), 'Appointment ID');
    expect(recordWords('2'), '', reason: 'an internal number says nothing to the admin');
    // The names the admin pages use, not the stored keys.
    expect(recordWords('booking_window_days', table: 'system_settings'), ': Booking window');
    expect(
      recordWords(
        'SV01',
        table: 'services',
        names: const AuditNames(services: {'SV01': 'General Consultation'}),
      ),
      ': General Consultation',
    );
    expect(recordWords('SV09', table: 'services'), ': SV09', reason: 'a code with no known name stays as it is');
    expect(recordWords(admin), '');
  });

  test('values: dates, times, yes or no, names, and typed text left as typed', () {
    expect(valueWords('birthdate', '1988-09-14'), '14 Sep 1988');
    expect(valueWords('starts_at', '13:00:00'), '1:00 PM');
    expect(valueWords('completed_at', DateTime(2026, 12, 3, 21, 58).toUtc().toIso8601String()), '3 Dec 2026, 9:58 PM');
    expect(valueWords('is_pwd', true), 'Yes');
    expect(valueWords('service_id', 'S01', names), 'General consultation');
    expect(valueWords('weekday', 4), 'Thursday');
    expect(valueWords('completed_by', 'cee1dd8f-faa4-4b6f-97b2-f907223a48cb', names), 'Account cee1dd8f');
    expect(valueWords('notes', 'for testing'), 'for testing');
    expect(valueWords('missing_fields', <String, dynamic>{}), 'Empty');
    expect(valueWords('filters', {'service_id': 'S01', 'days': 7}, names), 'Service: General consultation, Days: 7');
    expect(valueWords('x', {'redacted': true}), 'Redacted');
  });

  test('a new record shows its filled fields only', () {
    expect(recordCells({'id': 9, 'created_at': 'x', 'first_name': 'Ana', 'suffix': null, 'missing_fields': {}}), [
      ('First name', 'Ana'),
    ]);
  });
}
