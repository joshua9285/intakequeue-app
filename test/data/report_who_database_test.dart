import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/repositories/reports_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

/// A small local server stands in for Supabase and remembers what each request said.
void main() {
  group('what is sent to the database', () {
    late List<(String, Map<String, dynamic>)> calls;

    Future<SupabaseClient> client() async {
      calls = [];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        calls.add((request.uri.path, body.isEmpty ? {} : jsonDecode(body) as Map<String, dynamic>));
        request.response.headers.contentType = ContentType.json;
        request.response.write(request.uri.path.endsWith('simulated_dashboard') ? '{}' : '[]');
        await request.response.close();
      });
      return SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
    }

    final day = DateTime(2026, 12, 3);

    test('everyone: the same two arguments as before the filter existed', () async {
      final source = SupabaseReportsSource(await client());
      await source.visits(day, day, ReportData.pilot);
      expect(calls.single.$2, {'p_from': '2026-12-03', 'p_to': '2026-12-03'});
    });

    test('a group: the visits and the map send sex and age group, and nothing else about people', () async {
      final source = SupabaseReportsSource(await client());
      const who = ReportWho(sex: PatientSex.female, ageGroup: AgeGroup.senior);
      await source.visits(day, day, ReportData.pilot, who: who);
      expect(calls.last.$1, endsWith('report_visits'));
      expect(calls.last.$2, {'p_from': '2026-12-03', 'p_to': '2026-12-03', 'p_sex': 'F', 'p_age_group': '60+'});

      await source.barangayCounts(day, day, ReportData.pilot, who: who);
      expect(calls.last.$1, endsWith('barangay_service_counts'));
      expect(calls.last.$2, {'p_from': '2026-12-03', 'p_to': '2026-12-03', 'p_sex': 'F', 'p_age_group': '60+'});
    });

    test('a simulated dataset gets the same filter', () async {
      final source = SupabaseReportsSource(await client());
      const data = ReportData(7, 'Years');
      const who = ReportWho(ageGroup: AgeGroup.baby);
      await source.simulatedFigures(day, day, data, const [], who: who);
      expect(calls.last.$1, endsWith('simulated_dashboard'));
      expect(calls.last.$2['p_age_group'], '0-4');
      expect(calls.last.$2.containsKey('p_sex'), isFalse);
    });
  });
}
