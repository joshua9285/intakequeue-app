import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/desk_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

/// Found in the live test of 3 Dec 2026: a walk-in for the same patient and service twice in a day is refused by the
/// database, but the desk was not told the number the patient already has.
///
/// A small local server stands in for Supabase: it refuses the walk-in, and lists [visits] when asked.
Future<String> _walkInRefused({required String constraint, List<Map<String, dynamic>> visits = const []}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    await request.drain<void>();
    final refused = request.uri.path.endsWith('/rpc/register_walk_in');
    request.response
      ..statusCode = refused ? 409 : 200
      ..headers.contentType = ContentType.json
      ..write(
        jsonEncode(
          refused
              ? {'code': '23505', 'message': 'duplicate key value violates unique constraint "$constraint"'}
              : visits,
        ),
      );
    await request.response.close();
  });
  final client = SupabaseClient(
    'http://127.0.0.1:${server.port}',
    'key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  try {
    await SupabaseDeskSource(client).walkIn(1, 'S01');
    return 'not refused';
  } on QueueActionException catch (e) {
    return e.message;
  }
}

void main() {
  const twice = 'visit_services_visit_id_service_id_key';

  test('the same service twice in a day tells the desk the number the patient already has', () async {
    final message = await _walkInRefused(
      constraint: twice,
      visits: [
        {'queue_label': 'A-005'},
      ],
    );
    expect(message, 'This patient is already registered for this service today. Their queue number is A-005.');
  });

  test('without a number to show, it still says why', () async {
    expect(await _walkInRefused(constraint: twice), 'This patient is already registered for this service today.');
  });

  test('any other duplicate keeps the usual message', () async {
    expect(await _walkInRefused(constraint: 'x'), QueueActionException.duplicate);
  });
}
