import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/i18n/language.dart';
import 'package:intakequeue_app/data/models/patient_portal.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/desk_repository.dart';
import 'package:intakequeue_app/data/repositories/patient_portal_repository.dart';
import 'package:intakequeue_app/data/repositories/reports_repository.dart';
import 'package:intakequeue_app/data/repositories/run_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, PostgrestException, SupabaseClient;

/// A small local server stands in for Supabase and gives the same [answer] for every request to a path ending in a key.
Future<SupabaseClient> _client(Map<String, Object?> answers, {int status = 200}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    await request.drain<void>();
    final key = answers.keys.firstWhere(request.uri.path.endsWith, orElse: () => '');
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answers[key] ?? []));
    await request.response.close();
  });
  return SupabaseClient(
    'http://127.0.0.1:${server.port}',
    'key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
}

void main() {
  group('staff screens', () {
    test('a second walk-in for the same service shows the number the database names', () async {
      const said = 'This patient is already registered for this service today. Their queue number is A-005.';
      final client = await _client({
        'register_walk_in': {'code': 'P0001', 'message': said},
      }, status: 400);
      await expectLater(
        SupabaseDeskSource(client).walkIn(1, 'S01'),
        throwsA(isA<QueueActionException>().having((e) => e.message, 'message', said)),
      );
    });

    test('no service is offered on a weekday the RHU marked as closed', () async {
      final client = await _client({
        'rhu_hours': [
          {'is_open': false},
        ],
      });
      expect(await SupabaseDeskSource(client).servicesToday(), isEmpty);
    });

    test('a record that was not found keeps its sentence; a table check does not show its name', () {
      String said(String message, String code) =>
          describeError(PostgrestException(message: message, code: code)).message;
      expect(said('Patient record not found or archived', 'P0002'), 'Patient record not found or archived');
      expect(
        said('new row for relation "vital_signs" violates check constraint "vital_signs_check"', '23514'),
        'One of the values is not allowed. Check the details and try again.',
      );
    });
  });

  group('patient site', () {
    Future<String> refused(String message, String code) async {
      final client = await _client({
        'patients': {'code': code, 'message': message},
      }, status: 400);
      try {
        await SupabasePatientPortalSource(client).family();
        return 'not refused';
      } on PortalException catch (e) {
        return e.message;
      }
    }

    test('the sentences of the database are shown, and have a Filipino text', () async {
      const said = 'Book only for yourself or your family members';
      expect(await refused(said, '42501'), said);
      expect(translate(said, language: AppLanguage.filipino), isNot(said));
    });

    test('technical text is never shown', () async {
      const plain = 'Something went wrong. Refresh the page and try again.';
      expect(await refused('permission denied for table patients', '42501'), plain);
      expect(await refused('new row violates row-level security policy for table "patients"', '42501'), plain);
      expect(await refused('value too long for type character varying(20)', '22001'), plain);
      expect(await refused('new row for relation "patients" violates check constraint "x"', '23514'), plain);
    });

    test('a person registered twice and linked is listed once, under the record that was kept', () async {
      Map<String, Object?> row(int id, int? into) => {
        'id': id,
        'first_name': 'Sample $id',
        'relationship_to_holder': 'child',
        'merged_into_patient_id': into,
      };
      final client = await _client({
        'patients': [row(1, null), row(2, 1), row(3, 99)],
      });
      final people = await SupabasePatientPortalSource(client).family();
      // Record 3 was linked to a record this login cannot see, so it stays in the list.
      expect(people.map((p) => p.id), [1, 3]);
    });

    test('a booking of an earlier day is past, unless it still needs a new time', () {
      AppointmentItem booked(int days, {bool move = false}) => AppointmentItem(
        id: 1,
        referenceNo: 'IQ-1',
        patientId: 1,
        personName: 'Sample',
        serviceId: 'S01',
        serviceName: 'Consultation',
        date: rhuToday().add(Duration(days: days)),
        startsAt: '08:00',
        status: 'booked',
        needsReschedule: move,
      );
      expect(booked(0).isUpcoming, isTrue);
      expect(booked(-1).isUpcoming, isFalse);
      expect(booked(-1, move: true).isUpcoming, isTrue);
    });
  });

  test('reports read the visits and no-shows the database counts for every staff member', () async {
    final client = await _client({
      'report_visits': [
        {
          'date': '2026-12-03',
          'service_id': 'S01',
          'service': 'Consultation',
          'booked': true,
          'status': 'completed',
          'emergency': false,
          'outage': false,
          'arrived_at': '2026-12-03T00:30:00+00:00',
          'total': 42.5,
          'steps': [
            {'station': 'ST1', 'status': 'completed', 'wait': 3, 'service': 4.25},
            {'station': 'ST2', 'status': 'waiting', 'wait': null, 'service': null},
          ],
        },
      ],
      'report_no_shows': 2,
    });
    final source = SupabaseReportsSource(client);
    final day = DateTime(2026, 12, 3);
    final visit = (await source.visits(day, day, ReportData.pilot)).single;
    expect(visit.isBooked, isTrue);
    expect(visit.arrivedAt, DateTime(2026, 12, 3, 8, 30));
    expect(visit.totalMin, 42.5);
    expect(visit.steps.first.waitMin, 3);
    expect(visit.steps.first.serviceMin, 4.25);
    expect(visit.steps.last.waitMin, isNull);
    expect(await source.noShows(day, day, ReportData.pilot), 2);
  });
}
