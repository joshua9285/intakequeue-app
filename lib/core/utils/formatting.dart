import '../i18n/language.dart';

/// Formatting shared across screens. No package needed; keeps output the same on every device.
class Fmt {
  const Fmt._();

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// Queue numbers always show three digits: 7 -> "007". Priority lane gets a "P" in front.
  static String queueNumber(int number, {bool priority = false}) =>
      '${priority ? 'P-' : ''}${number.toString().padLeft(3, '0')}';

  /// "2 Dec 2026"
  static String date(DateTime d) => '${d.day} ${translate(_months[d.month - 1])} ${d.year}';

  /// "8:05 AM"
  static String time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// A database `time` such as "09:00" or "13:30:00" -> "9:00 AM" / "1:30 PM".
  static String clock(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first) ?? 0;
    final m = parts.length > 1 ? parts[1].padLeft(2, '0') : '00';
    return '${h % 12 == 0 ? 12 : h % 12}:$m ${h < 12 ? 'AM' : 'PM'}';
  }

  /// "45 min" or "1 h 5 min", for waiting and service times.
  static String minutes(int totalMinutes) {
    if (totalMinutes < 60) return '$totalMinutes min';
    final h = totalMinutes ~/ 60, m = totalMinutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  /// Database step_status value -> words on screen.
  static String stepStatus(String status) => switch (status) {
    'waiting' => translate('Waiting'),
    'called' => translate('Called'),
    'in_service' => translate('In service'),
    'completed' => translate('Completed'),
    'skipped' => translate('Skipped'),
    'not_served' => translate('Not served'),
    'cancelled' => translate('Cancelled'),
    _ => status,
  };
}
