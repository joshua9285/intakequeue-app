import '../../data/repositories/help_source.dart';

/// When the RHU opens next, for a page that would otherwise show an empty or stale queue at night.
class NextOpening {
  const NextOpening({required this.daysFromNow, required this.weekday, required this.opensAt});

  /// 0 today, 1 tomorrow, and so on.
  final int daysFromNow;

  /// ISO: 1 = Monday to 7 = Sunday.
  final int weekday;

  /// Database `time` text such as "08:00:00".
  final String opensAt;
}

/// Null while the RHU is open (lunch counts as open: the queue only pauses), or when the hours are not known.
/// Otherwise when it opens next. [now] is the time in the Philippines. Holidays are not counted: the RHU sets
/// those day by day, and the queue itself shows a notice then.
NextOpening? closedUntil(List<OpeningDay> days, DateTime now) {
  if (days.isEmpty) return null;
  int? minutes(String? time) {
    if (time == null) return null;
    final parts = time.split(':');
    final h = int.tryParse(parts.first), m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    return h == null || m == null ? null : h * 60 + m;
  }

  OpeningDay? on(int weekday) => days.where((d) => d.weekday == weekday).firstOrNull;
  final nowMinutes = now.hour * 60 + now.minute;
  final today = on(now.weekday);
  final opens = minutes(today?.opensAt), closes = minutes(today?.closesAt);
  if (today != null && today.isOpen && opens != null && closes != null) {
    if (nowMinutes >= opens && nowMinutes < closes) return null;
    if (nowMinutes < opens) return NextOpening(daysFromNow: 0, weekday: now.weekday, opensAt: today.opensAt!);
  }
  for (var ahead = 1; ahead <= 7; ahead++) {
    final weekday = (now.weekday - 1 + ahead) % 7 + 1;
    final day = on(weekday);
    if (day != null && day.isOpen && day.opensAt != null) {
      return NextOpening(daysFromNow: ahead, weekday: weekday, opensAt: day.opensAt!);
    }
  }
  return null;
}
