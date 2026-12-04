import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/utils/formatting.dart';
import 'package:intakequeue_app/core/utils/validators.dart';

void main() {
  final today = DateTime(2026, 12, 2);

  group('Validators', () {
    test('a new password needs 8 characters, a letter and a number', () {
      expect(Validators.password('abc123'), 'Use at least 8 characters');
      expect(Validators.password('abcdefgh'), 'Use at least one letter and one number');
      expect(Validators.password('12345678'), 'Use at least one letter and one number');
      expect(Validators.password('abcdefg1'), isNull);
    });

    test('mobile number accepts PH formats only', () {
      expect(Validators.mobileNumber('09171234567'), isNull);
      expect(Validators.mobileNumber('+639171234567'), isNull);
      expect(Validators.mobileNumber('0917-123-4567'), isNull);
      expect(Validators.mobileNumber('12345'), isNotNull);
      expect(Validators.mobileNumber(''), isNull, reason: 'optional by default');
      expect(Validators.mobileNumber('', isRequired: true), isNotNull);
    });

    test('a birthdate from month, day and year must be a real day', () {
      expect(Validators.dateFromParts(year: '1958', month: 5, day: '5'), DateTime(1958, 5, 5));
      expect(Validators.dateFromParts(year: ' 2024 ', month: 2, day: '29'), DateTime(2024, 2, 29), reason: 'leap year');
      expect(Validators.dateFromParts(year: '2023', month: 2, day: '29'), isNull);
      expect(Validators.dateFromParts(year: '1990', month: 2, day: '31'), isNull);
      expect(Validators.dateFromParts(year: '58', month: 5, day: '5'), isNull, reason: 'the year needs 4 digits');
      expect(Validators.dateFromParts(year: '1958', month: null, day: '5'), isNull);
      expect(Validators.dateFromParts(year: '1958', month: 5, day: ''), isNull);
      expect(Validators.dateFromParts(year: '1958', month: 13, day: '1'), isNull);
    });

    test('email', () {
      expect(Validators.email('patient@example.com'), isNull);
      expect(Validators.email('not-an-email'), isNotNull);
      expect(Validators.email(''), isNotNull);
    });

    test('birthdate cannot be in the future', () {
      expect(Validators.birthdate(DateTime(2027, 1, 1), today: today), isNotNull);
      expect(Validators.birthdate(DateTime(1990, 5, 1), today: today), isNull);
      expect(Validators.birthdate(null, today: today), isNotNull);
    });

    test('guardian needed under 18, same rule as the database', () {
      expect(Validators.needsGuardian(DateTime(2008, 12, 3), today: today), isTrue, reason: '17, birthday tomorrow');
      expect(Validators.needsGuardian(DateTime(2008, 12, 2), today: today), isFalse, reason: '18 today');
      expect(Validators.ageInYears(DateTime(1990, 12, 3), today: today), 35);
    });
  });

  group('Fmt', () {
    test('queue numbers have three digits and a P for priority', () {
      expect(Fmt.queueNumber(7), '007');
      expect(Fmt.queueNumber(123), '123');
      expect(Fmt.queueNumber(15, priority: true), 'P-015');
    });
    test('dates, times and minutes', () {
      expect(Fmt.date(today), '2 Dec 2026');
      expect(Fmt.time(DateTime(2026, 12, 2, 8, 5)), '8:05 AM');
      expect(Fmt.time(DateTime(2026, 12, 2, 13, 30)), '1:30 PM');
      expect(Fmt.time(DateTime(2026, 12, 2, 0, 0)), '12:00 AM');
      expect(Fmt.minutes(45), '45 min');
      expect(Fmt.minutes(65), '1 h 5 min');
    });
    test('step status words', () {
      expect(Fmt.stepStatus('in_service'), 'In service');
      expect(Fmt.stepStatus('not_served'), 'Not served');
    });
  });
}
