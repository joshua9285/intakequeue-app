import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/constants.dart';
import '../../../core/i18n/language.dart';
import '../../../core/utils/formatting.dart';
import '../../../data/repositories/help_source.dart';
import '../../../data/repositories/sample_help_source.dart';

/// Help for patients: how the site works and what to expect at the RHU. Public (no login), plain text, no outside service.
/// It describes only what this app does. Anything the RHU decides (service list, schedules, priority rules, fees,
/// what to bring) is either read from the RHU's own settings ([HelpSource]) or left to the front desk.
/// Every sentence is translated through `context.tr`, so the page follows the English / Filipino button.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.source = const SampleHelpSource()});

  final HelpSource source;

  /// (heading, [(question, answer)]). Kept in the order of a visit: before, at the RHU, afterwards.
  static const topics = <(String, List<(String, String)>)>[
    (
      'Booking',
      [
        (
          'How do I book an appointment?',
          'Log in, open Book, and follow the steps: who it is for, why you are visiting, the day and time, then a review. '
              'A reference number appears and the booking is listed in My appointments. '
              'Book only offers the days and times the RHU has opened.',
        ),
        (
          'Why is the day I want not shown?',
          'Book shows only the days the RHU is open. Tap Another day to see the calendar. Closed days, holidays and days too far ahead are greyed out there.',
        ),
        (
          'The time slot is full.',
          'Someone else took it first. Choose another time. Nothing was booked for you.',
        ),
        (
          'Can I book the same service twice on one day?',
          'No. The same person cannot book the same service twice on the same day.',
        ),
        (
          'Can I change or cancel a booking?',
          'Yes. Open My appointments, choose the booking, then Reschedule or Cancel. A cancelled time slot is given to other patients.',
        ),
        (
          'The RHU had to move my visit.',
          'Open My appointments and choose a new day or time. Your reference number stays the same, but a new day gives a new queue number.',
        ),
        (
          'Can I book for my child or a family member?',
          'Yes. Open Family, add the person, then choose them when you book. Each family member has their own patient number.',
        ),
        (
          'A service says it may be urgent.',
          'Come to the RHU at once and do not wait for your booked time. Tell the front desk when you arrive. You will be attended to outside the queue.',
        ),
        (
          'I have no phone or account.',
          'Go to the RHU desk. Staff will register you and give you a queue number. You can still be served as a walk-in.',
        ),
        (
          'Will I get a text message?',
          'No. No text messages are sent. Everything shows on the site, on My queue and on the queue display.',
        ),
      ],
    ),
    (
      'At the RHU',
      [
        (
          'What do I do when I arrive?',
          'Go to the front desk with your reference number. Staff check your reference number and identity, then check you in. '
              'Please come before your time slot. Running late? Tell the front desk when you arrive.',
        ),
        (
          'The desk says I am not eligible for check-in.',
          'The booking may be for another day or another service. The staff will tell you what to do next.',
        ),
        (
          'What is a queue number?',
          'You get one number for the whole visit and keep it as you move from station to station. '
              'The letter in front belongs to the service. A (P) means the priority lane, which the staff decide.',
        ),
        (
          'Which stations will I go to?',
          'Usually Vital Signs, then PhilHealth check and assessment, then Consultation, then Pharmacy. '
              'Your stations may differ by service. My queue shows where you are.',
        ),
        (
          'Where do I see which number is called?',
          'On My queue, which updates by itself, and on the queue display in the waiting area. '
              'The queue display shows queue numbers and stations only, never names.',
        ),
        (
          'The estimated turn changed.',
          'Estimates can change when other patients take more or less time. My queue updates by itself.',
        ),
        (
          'My number was skipped.',
          'Please see the station staff.',
        ),
        (
          'The station is paused.',
          'You keep your place. Please stay in the waiting area for a short while.',
        ),
        (
          'The page says the RHU is working on paper.',
          'The RHU system is not being used for now. Please go to the front desk. Staff will give you a queue number by hand.',
        ),
        (
          'Do I pay on this website?',
          'No. This website does not take any payment. For fees and PhilHealth, ask the front desk.',
        ),
      ],
    ),
    (
      'Your account',
      [
        (
          'How do I create an account?',
          'Choose Create patient account and agree to the privacy notice. Enter your mobile number or a username, '
              'and a password. An email is optional. After that you enter your basic information once.',
        ),
        (
          'The confirmation email did not come.',
          'This only applies if you gave an email. Check your spam folder. Open the link in the same browser you used to sign up. '
              'On another device, log in after opening it.',
        ),
        (
          'How can I log in?',
          'With your email, your username or your mobile number, and your password.',
        ),
        (
          'I forgot my password.',
          'If your account has an email, choose Forgot password on the log in page and use the link we send you. '
              'If it has no email, go to the RHU front desk with a valid ID for a temporary password, then change it on the Account page. '
              'RHU staff will never ask for your password.',
        ),
        (
          'How do I change my password, mobile number or username?',
          'Open Account. Changing your password asks for your current password first.',
        ),
        (
          'Why was I logged out?',
          'For your safety you are logged out after 30 minutes without use, with a warning first. Your appointments and queue number are kept.',
        ),
        (
          'My child has no phone. How do I register them?',
          'Use your own account and add them under Family. A parent or guardian agrees to the privacy notice on their behalf.',
        ),
        (
          'Someone is registered twice.',
          'The RHU admin checks it. Records are never merged automatically.',
        ),
      ],
    ),
    (
      'Your information and privacy',
      [
        (
          'What information do you keep?',
          'Basic information only: name, birthdate, sex, barangay, contact number and, for minors, a guardian. '
              'No medical history is asked on this site. Health staff may record your visit at the RHU.',
        ),
        (
          'Who can see my information?',
          'Only you and the authorized RHU staff who need it. The queue display never shows names.',
        ),
        (
          'Can I see, correct or delete my data?',
          'Yes. Open Privacy requests and ask for a copy, a correction, to withdraw consent, or to delete your data. '
              'The RHU checks your identity at the front desk first, then completes the request.',
        ),
        (
          'Are my past visits shown?',
          'Past visits lists the dates and services. Clinical details are kept by RHU health workers and are not shown here.',
        ),
      ],
    ),
    (
      'About this website',
      [
        (
          'Is this the official RHU system?',
          'It is an undergraduate thesis prototype for pilot testing at RHU Luisiana, from Southern Luzon State University, College of Engineering. '
              'It runs on its own and is not connected to the Department of Health systems.',
        ),
        (
          'How do I change the language or the colours?',
          'Use the language button and the light and dark button at the top of the page. The site remembers your choice in this browser.',
        ),
        (
          'Is it for staff too?',
          'RHU personnel use the staff door on the first page. A new staff account waits for admin approval before it can be used.',
        ),
      ],
    ),
  ];

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  HelpInfo? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final info = await widget.source.load();
      if (mounted) setState(() => _info = info);
    } catch (_) {
      // The questions below do not need the database; hours and services are just left out.
      if (mounted) setState(() => _info = const HelpInfo());
    }
  }

  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  /// "8:00 AM to 5:00 PM, closed 12:00 PM to 1:00 PM" or "Closed".
  String _hoursOf(BuildContext context, OpeningDay day) {
    if (!day.isOpen || day.opensAt == null || day.closesAt == null) return context.tr('Closed');
    // A no-break space keeps "1:00 PM" together, so a time never breaks over two lines.
    String clock(String t) => Fmt.clock(t).replaceAll(' ', ' ');
    final open = context.tr('{start} to {end}', {'start': clock(day.opensAt!), 'end': clock(day.closesAt!)});
    if (day.lunchStart == null || day.lunchEnd == null) return open;
    final lunch = context.tr('{start} to {end}', {'start': clock(day.lunchStart!), 'end': clock(day.lunchEnd!)});
    return '$open, ${context.tr('closed {time}', {'time': lunch})}';
  }

  /// Days next to each other with the same hours, as one line: "Monday to Friday", "Saturday and Sunday".
  List<(String, String)> _groupedHours(BuildContext context, List<OpeningDay> hours) {
    final groups = <(List<OpeningDay>, String)>[];
    for (final day in hours) {
      final text = _hoursOf(context, day);
      final last = groups.isEmpty ? null : groups.last;
      if (last != null && last.$2 == text && last.$1.last.weekday == day.weekday - 1) {
        last.$1.add(day);
      } else {
        groups.add(([day], text));
      }
    }
    String name(OpeningDay d) => context.tr(_weekdays[d.weekday - 1]);
    return [
      for (final (days, text) in groups)
        (
          switch (days.length) {
            1 => name(days.first),
            2 => context.tr('{a} and {b}', {'a': name(days.first), 'b': name(days.last)}),
            _ => context.tr('{start} to {end}', {'start': name(days.first), 'end': name(days.last)}),
          },
          text,
        ),
    ];
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Semantics(header: true, child: Text(context.tr(text), style: Theme.of(context).textTheme.titleLarge)),
  );

  Widget _hoursAndServices(BuildContext context, TextTheme text) {
    final info = _info;
    if (info == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final hours = info.hours;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(context, 'Opening hours and services'),
        const SizedBox(height: 8),
        if (hours.isEmpty && info.services.isEmpty)
          Text(context.tr('Ask the front desk for the opening hours and the list of services.'), style: text.bodyLarge),
        if (hours.isNotEmpty) ...[
          Text(context.tr('Opening hours'), style: text.titleMedium),
          const SizedBox(height: 4),
          for (final (days, time) in _groupedHours(context, hours))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '$days: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(text: time),
                  ],
                ),
                style: text.bodyLarge,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            context.tr('These are the hours set by the RHU. Book shows the days and times that can be booked.'),
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
        if (info.services.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(context.tr('Services'), style: text.titleMedium),
          const SizedBox(height: 4),
          for (final service in info.services)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(service.name, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                  for (final line in [service.description, service.who, service.scheduleNote])
                    if (line != null && line.trim().isNotEmpty) Text(line, style: text.bodyMedium),
                ],
              ),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    // Two columns on a wide screen, so the page is not one narrow strip with empty sides.
    final wide = width >= 1000 * MediaQuery.textScalerOf(context).scale(16) / 16;

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(context.tr('Help'), style: text.headlineLarge)),
        const SizedBox(height: 8),
        Text(
          context.tr('How to book, what to expect at the RHU, and how your information is used.'),
          style: text.bodyLarge,
        ),
      ],
    );
    final questions = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (heading, questions)) in HelpScreen.topics.indexed) ...[
          // In two columns the first topic lines up with the top of the page.
          if (wide && i == 0)
            Semantics(header: true, child: Text(context.tr(heading), style: text.titleLarge))
          else
            _heading(context, heading),
          for (final (question, answer) in questions)
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
              expandedAlignment: Alignment.centerLeft,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(context.tr(question), style: text.titleMedium),
              children: [Text(context.tr(answer), style: text.bodyLarge)],
            ),
        ],
      ],
    );
    final more = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _hoursAndServices(context, text),
        const SizedBox(height: 24),
        Text(context.tr(AppText.helpDisclaimer), style: text.bodyMedium),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            OutlinedButton.icon(
              onPressed: () => context.go(Routes.display),
              icon: const Icon(Icons.tv_outlined),
              label: Text(context.tr('Open the queue display')),
            ),
            TextButton(
              // No side padding, so the link starts on the same line as the text above it.
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => context.go(Routes.landing),
              child: Text(context.tr('Back to the first page')),
            ),
          ],
        ),
      ],
    );

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: width >= 700 ? 24 : 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 1280 : 760),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The page title, then the RHU's own hours and services, beside the questions.
                    Expanded(
                      flex: 4,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, more]),
                    ),
                    const SizedBox(width: 56),
                    Expanded(flex: 7, child: questions),
                  ],
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, questions, more]),
        ),
      ),
    );
  }
}
