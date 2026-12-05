import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Sample numbers whose reviews can be made to fail.
class _Source extends SampleReportsSource {
  _Source({this.failSave = false});
  final bool failSave;
  final saved = <String>[];

  @override
  Future<void> addTrendReview(
    ReportData data, {
    required String category,
    String? barangay,
    required String method,
    required bool possibleIncrease,
    required String note,
  }) async {
    if (failSave) throw Exception('row-level security');
    saved.add(note);
    return super.addTrendReview(
      data,
      category: category,
      barangay: barangay,
      method: method,
      possibleIncrease: possibleIncrease,
      note: note,
    );
  }
}

Future<void> _open(WidgetTester t, SampleReportsSource source) async {
  t.view.physicalSize = const Size(1536, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), reports: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.reportsPrediction);
  await t.pumpAndSettle();
}

final _noteField = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));

void main() {
  setUp(SampleReportsSource.forgetReviews);

  testWidgets('a review needs a note, is saved with the method, and shows on the page', (t) async {
    final source = _Source();
    await _open(t, source);
    expect(find.text('Not reviewed yet.'), findsOneWidget);

    await t.tap(find.text('Mark as reviewed'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save review'));
    await t.pumpAndSettle();
    expect(find.textContaining('Write at least 3 letters'), findsOneWidget, reason: 'an empty note is refused');
    expect(source.saved, isEmpty);

    await t.enterText(_noteField, 'Seen with the nurse in charge. No action needed.');
    await t.tap(find.text('Save review'));
    await t.pumpAndSettle();

    expect(source.saved, ['Seen with the nurse in charge. No action needed.']);
    expect(find.text('Seen with the nurse in charge. No action needed.'), findsOneWidget);
    expect(find.text('Not reviewed yet.'), findsNothing);
    expect(find.textContaining('This review is in the audit log'), findsOneWidget);
  });

  testWidgets('cancelling saves nothing', (t) async {
    final source = _Source();
    await _open(t, source);
    await t.tap(find.text('Mark as reviewed'));
    await t.pumpAndSettle();
    await t.enterText(_noteField, 'A note');
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(source.saved, isEmpty);
    expect(find.text('Not reviewed yet.'), findsOneWidget);
  });

  testWidgets('when the database refuses, the person is told and nothing is shown as saved', (t) async {
    await _open(t, _Source(failSave: true));
    await t.tap(find.text('Mark as reviewed'));
    await t.pumpAndSettle();
    await t.enterText(_noteField, 'A note for the record');
    await t.tap(find.text('Save review'));
    await t.pumpAndSettle();
    expect(find.textContaining('Could not save the review'), findsOneWidget);
    expect(find.text('Not reviewed yet.'), findsOneWidget);
  });
}
