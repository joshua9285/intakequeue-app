import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/widgets/paragraph.dart';
import 'package:material_ui/material_ui.dart';

const _long =
    'Book a visit and follow your queue number online. No phone? Register at the RHU desk and watch the queue '
    'display. Your number stays with you from station to station until the end of your visit.';

TextAlign? _align(WidgetTester t) => t.widget<Text>(find.text(_long)).textAlign;

Future<void> _show(WidgetTester t, double width, {double scale = 1}) async {
  await t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(1200, 900), textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: const Paragraph(_long, style: TextStyle(fontSize: 16))),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a wide paragraph is justified', (t) async {
    await _show(t, 600);
    expect(_align(t), TextAlign.justify);
  });

  testWidgets('a narrow column or large text stays left-aligned, so no gaps open between words', (t) async {
    await _show(t, 260);
    expect(_align(t), TextAlign.start);
    await _show(t, 600, scale: 2);
    expect(_align(t), TextAlign.start);
  });

  testWidgets('works inside a dialog, which sizes itself to its content', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AlertDialog(content: Paragraph(_long))),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text(_long), findsOneWidget);
  });
}
