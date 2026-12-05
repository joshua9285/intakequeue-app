import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/repositories/connection_watch.dart';
import 'package:intakequeue_app/features/staff/widgets/door_panel.dart';
import 'package:intakequeue_app/features/staff/widgets/staff_page.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme ?? AppTheme.light,
  home: Scaffold(body: child),
);

const _page = StaffPage(title: 'Front desk', intro: 'Intro', children: [Text('Body')]);

void main() {
  testWidgets('shows title, intro and children', (tester) async {
    await tester.pumpWidget(_app(_page));
    expect(find.text('Front desk'), findsOneWidget);
    expect(find.text('Intro'), findsOneWidget);
    expect(find.text('Body'), findsOneWidget);
  });

  testWidgets('band is Palette.line in light and Palette.headerDark in dark', (tester) async {
    ColoredBox band() =>
        tester.widget<ColoredBox>(find.descendant(of: find.byType(StaffPage), matching: find.byType(ColoredBox)).first);
    await tester.pumpWidget(_app(_page));
    expect(band().color, Palette.line);
    await tester.pumpWidget(_app(_page, theme: AppTheme.dark));
    await tester.pumpAndSettle();
    expect(band().color, Palette.headerDark);
  });

  testWidgets('gutter is 24 at 700 wide and 20 below', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final (width, gutter) in [(700.0, 24.0), (699.0, 20.0)]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(_app(_page));
      expect(StaffPage.gutterOf(tester.element(find.text('Body'))), gutter);
    }
  });

  group('offline banner', () {
    ConnectionWatch watch({required bool offline}) {
      var now = DateTime(2026, 12, 3, 9);
      final w = ConnectionWatch(ping: () async {}, now: () => now);
      if (offline) {
        w.failed();
        now = now.add(const Duration(minutes: 5));
        w.failed();
      }
      return w;
    }

    testWidgets('shows the paper banner when offline', (tester) async {
      await tester.pumpWidget(_app(ConnectionScope(watch: watch(offline: true), child: _page)));
      expect(find.text("Can't reach the server"), findsOneWidget);
      expect(find.text('Time done'), findsOneWidget);
    });

    testWidgets('no banner when online or without a watch', (tester) async {
      await tester.pumpWidget(_app(ConnectionScope(watch: watch(offline: false), child: _page)));
      expect(find.text("Can't reach the server"), findsNothing);
      await tester.pumpWidget(_app(_page));
      expect(find.text("Can't reach the server"), findsNothing);
    });
  });

  testWidgets('door panel uses ink and the dark theme', (tester) async {
    await tester.pumpWidget(_app(const DoorPanel(child: Text('A-014'))));
    final box = tester.widget<Container>(find.ancestor(of: find.text('A-014'), matching: find.byType(Container)).first);
    expect((box.decoration! as BoxDecoration).color, Palette.ink);
    expect(Theme.of(tester.element(find.text('A-014'))).brightness, Brightness.dark);
  });
}
