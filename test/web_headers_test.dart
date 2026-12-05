import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The host sends the security headers in web/_headers (Netlify). Its Content-Security-Policy must be the
/// one in web/index.html plus frame-ancestors, or one of the two would block what the other allows.
void main() {
  final html = File('web/index.html').readAsStringSync();
  final headers = File('web/_headers').readAsStringSync();

  test('the header policy is the page policy plus frame-ancestors', () {
    final page = RegExp(r'http-equiv="Content-Security-Policy" content="([^"]+)"').firstMatch(html)!.group(1);
    final host = RegExp(r'Content-Security-Policy: (.+)').firstMatch(headers)!.group(1)!.trim();
    expect(host, "$page; frame-ancestors 'none'");
  });

  test('search engines are told not to list the site (staff, admin and patient pages)', () {
    expect(headers, contains('X-Robots-Tag: noindex, nofollow'));
    expect(html, contains('<meta name="robots" content="noindex, nofollow">'));
    expect(File('web/robots.txt').readAsStringSync(), contains('Disallow: /'));
  });

  test('every header in docs/security/hosting-headers.md is sent', () {
    for (final name in [
      'Strict-Transport-Security: max-age=31536000; includeSubDomains',
      'X-Content-Type-Options: nosniff',
      'Referrer-Policy: strict-origin-when-cross-origin',
      'Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=()',
      'Cache-Control: no-cache',
    ]) {
      expect(headers, contains(name));
    }
  });
}
