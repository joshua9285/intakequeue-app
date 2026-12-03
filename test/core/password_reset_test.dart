import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/utils/password_rules.dart';
import 'package:intakequeue_app/core/utils/reset_throttle.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PasswordRules', () {
    test('accepts a long password with a letter and a number', () {
      expect(PasswordRules.isStrong('blue-river-42'), isTrue);
    });
    test('rejects short, letters-only, numbers-only, common and repeated passwords', () {
      for (final p in ['abc12', 'onlyletters', '1234567890123', 'Password123', 'aaaaaaaa1']) {
        expect(PasswordRules.isStrong(p), isFalse, reason: p);
      }
    });
    test('rejects a password that contains the email name', () {
      expect(PasswordRules.isStrong('maria.santos9', email: 'maria.santos@example.com'), isFalse);
      expect(PasswordRules.isStrong('blue-river-42', email: 'maria.santos@example.com'), isTrue);
    });
    test('rejects more than 72 characters', () {
      expect(PasswordRules.isStrong('a1${'x' * 80}'), isFalse);
    });
    test('an empty password meets nothing', () {
      expect(PasswordRules.check('').every((c) => !c.met), isTrue);
    });
  });

  group('ResetThrottle', () {
    var now = DateTime(2026, 12, 3, 9);
    late ResetThrottle throttle;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 3, 9);
      throttle = ResetThrottle(now: () => now);
    });

    test('allows the first request', () async {
      expect(await throttle.waitTime(), isNull);
    });
    test('makes people wait 60 seconds between requests', () async {
      await throttle.record();
      now = now.add(const Duration(seconds: 20));
      expect((await throttle.waitTime())!.inSeconds, 40);
      now = now.add(const Duration(seconds: 41));
      expect(await throttle.waitTime(), isNull);
    });
    test('allows 5 an hour, then waits for the oldest to age out', () async {
      for (var i = 0; i < 5; i++) {
        await throttle.record();
        now = now.add(const Duration(minutes: 2));
      }
      final wait = await throttle.waitTime();
      expect(wait, isNotNull);
      expect(wait!.inMinutes, inInclusiveRange(48, 50));
      now = now.add(const Duration(minutes: 51));
      expect(await throttle.waitTime(), isNull);
    });
    test('the wait survives a reload (it is saved)', () async {
      await throttle.record();
      expect(await ResetThrottle(now: () => now).waitTime(), isNotNull);
    });
  });
}
