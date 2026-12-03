import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/utils/validators.dart';

/// Sign-up, Account and the reset page must all refuse the same weak passwords.
void main() {
  test('accepts a long enough password with a letter and a number', () {
    expect(Validators.password('Luisiana-2026x'), isNull);
    expect(Validators.password('longenough1'), isNull);
  });

  test('refuses short, letters-only, numbers-only, common and repeated passwords', () {
    expect(Validators.password(null), isNotNull);
    expect(Validators.password('short1'), isNotNull);
    expect(Validators.password('onlyletters'), isNotNull);
    expect(Validators.password('12345678901'), isNotNull);
    expect(Validators.password('password123'), isNotNull);
    expect(Validators.password('aaaaaaaa1'), isNotNull);
  });

  test('refuses more than 72 characters, which the server would silently cut', () {
    expect(Validators.password('a1${'x' * 71}'), isNotNull);
  });
}
