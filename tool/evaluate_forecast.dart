// Trains and tests the forecast on every barangay and category of the simulated weekly counts,
// and writes docs/prediction/evaluation.md. Uses the same code as the app.
// Run:  dart run tool/evaluate_forecast.dart
import 'dart:io';

import 'package:intakequeue_app/data/models/forecast.dart';
import 'package:intakequeue_app/data/models/reports.dart';

const sqlFile = 'supabase/datasets/5_simulated_weekly_counts.sql';

/// Category code and weekly counts from 2024 week 1, one per barangay.
List<(String, List<int>)> readCounts(String sql) => [
  for (final m in RegExp(r"\('\d{10}','(M\d+)','\{([\d,]+)\}'\)").allMatches(sql))
    (m[1]!, [for (final v in m[2]!.split(',')) int.parse(v)]),
];

List<WeekPoint> points(List<int> cases) => [
  for (final (i, c) in cases.indexed) WeekPoint(2024 + i ~/ 52, 1 + i % 52, c),
];

void main() {
  final names = {
    for (final m in RegExp(
      r"\('(M\d+)',\d+,'((?:[^']|'')*)'",
    ).allMatches(File('supabase/datasets/1_reference_data.sql').readAsStringSync()))
      m[1]!: m[2]!,
  };
  final counts = readCounts(File(sqlFile).readAsStringSync());
  final ids = {for (final c in counts) c.$1}.toList()..sort((a, b) => names[a]!.compareTo(names[b]!));
  List<List<int>> series(String id) => [
    for (final c in counts)
      if (c.$1 == id) c.$2,
  ];
  String n(double v) => v.toStringAsFixed(2);

  final together = StringBuffer(), alone = StringBuffer(), learned = StringBuffer();
  for (final id in ids) {
    final rows = series(id);
    final f = Forecast.of(points([for (var i = 0; i < rows.first.length; i++) rows.fold(0, (t, r) => t + r[i])]))!;
    together.writeln('| ${names[id]} | ${n(f.maeBaseline)} | ${n(f.maeModel)} | ${f.method.label} |');
    learned.writeln(
      '| ${names[id]} | ${f.model.examples} | ${n(f.model.average)} | ${f.model.weights.map(n).join(' | ')} |',
    );
    final all = [for (final r in rows) Forecast.of(points(r))!];
    final wins = all.where((f) => f.method == ForecastMethod.linearRegression).length;
    alone.writeln(
      '| ${names[id]} | $wins of ${all.length} | ${n(mean([for (final f in all) f.maeBaseline]))} '
      '| ${n(mean([for (final f in all) f.maeModel]))} |',
    );
  }
  final out =
      '''
# Test of the possible-trends forecast

**Simulated data · possible trend for staff review · not a diagnosis**

Made by `dart run tool/evaluate_forecast.dart`. Do not edit by hand.

- Data: `$sqlFile`, ${counts.first.$2.length} weeks, ${counts.length} barangay series.
- Trained on all weeks but the last ${ForecastRules.testWeeks}, then tested on those in ${ForecastRules.testRounds} rounds of ${ForecastRules.horizon}-week forecasts.
- Error: mean absolute error (MAE) in cases a week. Lower is better; the moving average wins ties.
- These numbers show how the method does on simulated data. They say nothing about real cases.

## All barangays together

| Category | MAE, moving average | MAE, linear regression | Used |
|---|---|---|---|
$together
## Each barangay on its own

| Category | Regression closer in | Mean MAE, moving average | Mean MAE, linear regression |
|---|---|---|---|
$alone
## Weights learned (all barangays together, trained on all weeks)

Change in weekly cases when the input is one standard deviation above its average.

| Category | Training weeks | Average | ${TrendModel.inputs.join(' | ')} |
|---|---|---|${'---|' * TrendModel.inputs.length}
$learned''';
  File('docs/prediction/evaluation.md')
    ..createSync(recursive: true)
    ..writeAsStringSync(out);
  stdout.write(out);
}
