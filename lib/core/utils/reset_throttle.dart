import 'package:shared_preferences/shared_preferences.dart';

/// Slows down "send reset link" and "send the link again" (new account) on this browser: a wait between requests
/// and a limit per hour.
///
/// This is a courtesy and a brake on accidents and lazy abuse, nothing more: anyone can clear browser
/// storage or call the server directly. The real limit is the one in Supabase Auth (email rate limit),
/// which the screen also handles. Both are on purpose.
class ResetThrottle {
  ResetThrottle({DateTime Function()? now, this.key = 'reset_link_requests'}) : _now = now ?? DateTime.now;

  static const cooldown = Duration(seconds: 60);
  static const maxPerHour = 5;

  /// Where the times are kept; each kind of link has its own.
  final String key;

  final DateTime Function() _now;

  /// How long to wait before the next request, or null when one may be sent now.
  Future<Duration?> waitTime() async {
    final times = await _recent();
    if (times.isEmpty) return null;
    final now = _now();
    final sinceLast = now.difference(times.last);
    if (sinceLast < cooldown) return cooldown - sinceLast;
    if (times.length >= maxPerHour) {
      final free = times.first.add(const Duration(hours: 1));
      return free.difference(now);
    }
    return null;
  }

  /// Remember that a request was sent now.
  Future<void> record() async {
    final times = await _recent()
      ..add(_now());
    await _save(times);
  }

  Future<List<DateTime>> _recent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cutoff = _now().subtract(const Duration(hours: 1));
      final times =
          (prefs.getStringList(key) ?? [])
              .map((s) => DateTime.fromMillisecondsSinceEpoch(int.tryParse(s) ?? 0))
              .where((t) => t.isAfter(cutoff) && !t.isAfter(_now()))
              .toList()
            ..sort();
      return times;
    } catch (_) {
      return []; // storage blocked: the server limit still applies
    }
  }

  Future<void> _save(List<DateTime> times) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, [for (final t in times) '${t.millisecondsSinceEpoch}']);
    } catch (_) {
      // Nothing to do; see the note above.
    }
  }
}
