import 'help_source.dart';

/// Made-up hours and services for tests and previews. Not the RHU's real schedule.
class SampleHelpSource implements HelpSource {
  const SampleHelpSource();

  @override
  Future<HelpInfo> load() async => HelpInfo(
    services: const [
      HelpService(name: 'Consultation', description: 'Sample service for previews.'),
      HelpService(name: 'Immunization', who: 'Sample: infants and children'),
    ],
    hours: [
      for (var day = 1; day <= 5; day++)
        OpeningDay(
          weekday: day,
          isOpen: true,
          opensAt: '08:00:00',
          closesAt: '17:00:00',
          lunchStart: '12:00:00',
          lunchEnd: '13:00:00',
        ),
      const OpeningDay(weekday: 6, isOpen: false),
      const OpeningDay(weekday: 7, isOpen: false),
    ],
  );
}
