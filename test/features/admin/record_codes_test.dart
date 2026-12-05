import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/features/admin/widgets/record_editor.dart';

/// A code left empty on an Add form is made for the admin, so nobody has to invent a database key.
void main() {
  test('a numbered code takes the next number of its series', () {
    final next = nextCode('service_id', 'SV');
    expect(
      next({}, [
        {'service_id': 'SV01'},
        {'service_id': 'SV03'},
        {'service_id': 'OTHER'},
      ]),
      'SV04',
    );
    expect(next({}, []), 'SV01');
    expect(
      nextCode('station_id', 'ST', width: 1)({}, [
        {'station_id': 'ST4'},
      ]),
      'ST5',
    );
  });

  test('a code from a name is plain letters and underscores, and never one already used', () {
    final make = codeFromName('purpose_code', 'label');
    expect(make({'label': 'Check-up (adult)'}, []), 'check_up_adult');
    expect(
      make(
        {'label': 'Check-up'},
        [
          {'purpose_code': 'check_up'},
        ],
      ),
      'check_up_2',
    );
    expect(
      codeFromName('priority_group_code', 'label', upper: true)({'label': 'Person with disability'}, []),
      'PERSON_WITH_DISABILITY',
    );
  });
}
