import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';

/// Save errors in plain words: a rule the database names gets its own sentence.
void main() {
  test('a named rule says which values clash', () {
    expect(
      explainWrite(
        '23505',
        'duplicate key value violates unique constraint "service_stations_service_id_step_order_key"',
      ),
      'This service already has a step with that number.',
    );
    expect(
      explainWrite(
        '23514',
        'new row for relation "service_schedules" violates check constraint "service_schedules_check"',
      ),
      'Ends at must be after Starts at.',
    );
    expect(
      explainWrite(
        '23514',
        'new row for relation "service_schedules" violates check constraint "service_schedules_check1"',
      ),
      'Effective until cannot be before Effective from.',
    );
    expect(
      explainWrite('23514', 'new row for relation "services" violates check constraint "services_check"'),
      'The maximum age cannot be below the minimum age.',
    );
  });

  test('an unknown rule still gets general words, and a database sentence is shown as it is', () {
    expect(
      explainWrite('23514', 'new row for relation "stations" violates check constraint "stations_servers_check"'),
      'One of the values is not allowed. Check the numbers, dates and times.',
    );
    expect(explainWrite('23514', 'That time slot is full'), 'That time slot is full');
    expect(
      explainWrite('23505', 'duplicate key value violates unique constraint "services_name_key"'),
      'That code or name is already used. Choose a different one.',
    );
  });
}
