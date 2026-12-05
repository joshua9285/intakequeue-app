import 'package:supabase_flutter/supabase_flutter.dart';

/// A service the RHU has confirmed (services.status = 'confirmed').
class HelpService {
  const HelpService({required this.name, this.description, this.who, this.scheduleNote});

  final String name;
  final String? description;

  /// Who the service is for, in the RHU's words.
  final String? who;
  final String? scheduleNote;
}

/// One row of rhu_hours. Times are database `time` text such as "08:00:00".
class OpeningDay {
  const OpeningDay({
    required this.weekday,
    required this.isOpen,
    this.opensAt,
    this.closesAt,
    this.lunchStart,
    this.lunchEnd,
  });

  /// ISO: 1 = Monday to 7 = Sunday.
  final int weekday;
  final bool isOpen;
  final String? opensAt, closesAt, lunchStart, lunchEnd;
}

class HelpInfo {
  const HelpInfo({this.services = const [], this.hours = const []});

  final List<HelpService> services;
  final List<OpeningDay> hours;
}

/// What the Help page reads from the RHU's own settings, so that nothing about hours or services is typed into the code.
/// Both tables can be read before login. Only confirmed services are listed; the others are still being confirmed.
abstract class HelpSource {
  Future<HelpInfo> load();
}

class SupabaseHelpSource implements HelpSource {
  SupabaseHelpSource(this._client);

  final SupabaseClient _client;

  @override
  Future<HelpInfo> load() async {
    final services = await _client
        .from('services')
        .select('name, description, who, schedule_note')
        .eq('status', 'confirmed')
        .eq('is_active', true)
        .order('sort_order', ascending: true)
        .order('name', ascending: true);
    final hours = await _client
        .from('rhu_hours')
        .select('weekday, is_open, opens_at, closes_at, lunch_start, lunch_end')
        .order('weekday', ascending: true);
    return HelpInfo(
      services: [
        for (final row in services)
          HelpService(
            name: row['name'] as String,
            description: row['description'] as String?,
            who: row['who'] as String?,
            scheduleNote: row['schedule_note'] as String?,
          ),
      ],
      hours: [
        for (final row in hours)
          OpeningDay(
            weekday: row['weekday'] as int,
            isOpen: row['is_open'] as bool,
            opensAt: row['opens_at'] as String?,
            closesAt: row['closes_at'] as String?,
            lunchStart: row['lunch_start'] as String?,
            lunchEnd: row['lunch_end'] as String?,
          ),
      ],
    );
  }
}
