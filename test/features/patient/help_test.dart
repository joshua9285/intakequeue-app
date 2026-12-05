import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/repositories/help_source.dart';
import 'package:intakequeue_app/data/repositories/sample_help_source.dart';
import 'package:intakequeue_app/features/patient/help/help_screen.dart';
import 'package:material_ui/material_ui.dart';

class _Down implements HelpSource {
  @override
  Future<HelpInfo> load() async => throw Exception('offline');
}

Future<void> show(WidgetTester t, HelpSource source) async {
  t.view.physicalSize = const Size(1280, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: HelpScreen(source: source)),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('answers open on tap and the page says it is not medical advice', (t) async {
    await show(t, const SampleHelpSource());
    expect(find.text('How do I book an appointment?'), findsOneWidget);
    expect(find.textContaining('not medical advice'), findsOneWidget);
    await t.tap(find.text('What is a queue number?'));
    await t.pumpAndSettle();
    expect(find.textContaining('keep it as you move'), findsOneWidget);
  });

  testWidgets('opening hours and services come from the RHU settings', (t) async {
    await show(t, const SampleHelpSource());
    expect(find.text('Opening hours'), findsOneWidget);
    // Days with the same hours share one line, and a time never breaks over two lines (no-break spaces).
    const nb = ' ';
    expect(
      find.textContaining('Monday to Friday: 8:00${nb}AM to 5:00${nb}PM, closed 12:00${nb}PM to 1:00${nb}PM', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Saturday and Sunday: Closed', findRichText: true), findsOneWidget);
    expect(find.textContaining('Tuesday', findRichText: true), findsNothing);
    expect(find.text('Immunization'), findsOneWidget);
  });

  testWidgets('when the settings cannot be read the page still helps and sends the person to the desk', (t) async {
    await show(t, _Down());
    expect(find.text('How do I book an appointment?'), findsOneWidget);
    expect(find.textContaining('Ask the front desk for the opening hours'), findsOneWidget);
  });

  test('the written answers promise nothing the RHU has not confirmed', () {
    final all = [
      for (final (_, qs) in HelpScreen.topics)
        for (final (q, a) in qs) '$q $a'.toLowerCase(),
    ].join(' ');
    // Prices, free services, priority rules, medical advice and diagnosis belong to the RHU, not to this page.
    for (final banned in [
      'free of charge',
      'for free',
      'peso',
      '₱',
      'senior citizen',
      'pregnant',
      'diagnos',
      'medicine',
      'should take',
    ]) {
      expect(all.contains(banned), isFalse, reason: banned);
    }
  });
}
