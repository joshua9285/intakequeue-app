import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/models/desk.dart';
import 'package:intakequeue_app/data/repositories/run_action.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

NewPatient _new({bool noPhone = false, String? contact = '09171234567'}) => NewPatient(
  firstName: 'Test',
  lastName: 'Walkin',
  birthdate: DateTime(1990, 1, 1),
  sex: 'F',
  barangayCode: 'B01',
  contactNumber: noPhone ? null : contact,
  noPhone: noPhone,
  cards: const CardDetails(),
);

void main() {
  test('search finds by any word of the name and by birthdate', () async {
    final source = SampleDeskSource();
    final byName = await source.findPatients('patient 3');
    expect(byName.map((p) => p.fullName), contains('Sample Patient 3'));
    final all = await source.findPatients('sample');
    final one = all.first;
    final byBirth = await source.findPatients('sample', birthdate: one.birthdate);
    expect(byBirth.every((p) => p.birthdate == one.birthdate), isTrue);
    expect(await source.findPatients('nobody here'), isEmpty);
  });

  test('register adds the patient with consent; no phone saves missing_fields', () async {
    final source = SampleDeskSource();
    final before = (await source.findPatients('test')).length;
    final p = await source.registerPatient(_new());
    expect((await source.findPatients('test')).length, before + 1);
    expect(source.hasConsent(p.id), isTrue);
    expect(_new(noPhone: true).toRow('front_desk')['missing_fields'], {'contact_number': 'No phone'});
    expect(_new(noPhone: true).toRow('front_desk').containsKey('contact_number'), isFalse);
    expect(_new().toRow('outage_encoding')['registration_channel'], 'outage_encoding');
  });

  test('card details: a ticked card without its number is not yet checked', () {
    const member = DeskPatient(id: 1, patientNo: 'P1', firstName: 'A', lastName: 'B', philhealthMembership: 'member');
    expect(member.philhealthUnchecked, isTrue);
    const pwd = DeskPatient(id: 1, patientNo: 'P1', firstName: 'A', lastName: 'B', isPwd: true);
    expect(pwd.pwdUnchecked, isTrue);
    expect(const CardDetails(isPwd: false, pwdIdNo: 'X').toRow()['pwd_id_no'], isNull);
  });

  test('priority groups come from the source', () async {
    final groups = await SampleDeskSource().priorityGroups();
    expect(groups.map((g) => g.code), ['senior', 'pwd', 'pregnant']);
    expect(groups.first.minAge, 60);
  });

  test('describeError keeps the database sentences and replaces the rest', () {
    expect(
      describeError(const PostgrestException(message: 'Record the data privacy consent first', code: '23514')).message,
      'Record the data privacy consent first',
    );
    expect(
      describeError(const PostgrestException(message: 'new row violates row-level security policy', code: '42501'))
          .message,
      QueueActionException.notAllowed,
    );
    expect(
      describeError(
        const PostgrestException(
          message: 'duplicate key value violates unique constraint "visits_one_per_day"',
          code: '23505',
        ),
      ).message,
      startsWith('This patient already has a visit on that day.'),
    );
  });
}
