/// The plain names and limits of the RHU settings, shared by Settings and the Audit log so a rule has one
/// name everywhere.
library;

/// The known number rules: a plain title, the unit the admin types, and realistic limits.
/// A setting not listed here still works, as "Value" from 0 to 99999.
typedef SettingRule = ({String title, String unit, String word, int min, int max});

const Map<String, SettingRule> settingRules = {
  'booking_window_days': (title: 'Booking window', unit: 'Days ahead', word: 'days', min: 1, max: 365),
  'late_grace_minutes': (title: 'Grace period for late patients', unit: 'Minutes', word: 'minutes', min: 0, max: 240),
  'no_show_cutoff_minutes': (title: 'No-show cutoff', unit: 'Minutes', word: 'minutes', min: 0, max: 240),
  'recall_limit': (title: 'Recall limit', unit: 'Times', word: 'times', min: 1, max: 10),
  'small_count_threshold': (title: 'Hide small report counts', unit: 'Smallest count shown', word: '', min: 0, max: 50),
};

/// "Booking window" for a known rule; "Some new rule" for one not listed yet.
String settingTitle(Object? key) {
  final known = settingRules['$key']?.title;
  if (known != null) return known;
  final s = '$key'.replaceAll('_', ' ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
