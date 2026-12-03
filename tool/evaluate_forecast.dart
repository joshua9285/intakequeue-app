// Trains and tests the forecast on every barangay and category of the simulated weekly counts,
// and writes docs/prediction/evaluation.md. Uses the same code as the app.
// Run:  dart run tool/evaluate_forecast.dart
import 'dart:io';

import 'package:intakequeue_app/data/models/forecast.dart';
import 'package:intakequeue_app/data/models/reports.dart';

const file = 'supabase/datasets/weekly_counts_2020_2026.txt';

/// Category and weekly counts, one per barangay.
List<(String, List<int>)> readCounts(String text) => [
  for (final line in text.split('\n'))
    if (line.isNotEmpty && !line.startsWith('#'))
      (line.split('|')[0], [for (final v in line.split('|')[2].split(',')) int.parse(v.trim())]),
];

/// The first week starts on Monday, 30 Dec 2019 (2020 week 1).
List<WeekPoint> points(List<int> cases) {
  var year = 2020, week = 0;
  return [
    for (final c in cases)
      () {
        week++;
        if (week > 53 || (week == 53 && mondayOf(year, 53) == mondayOf(year + 1, 1))) {
          year++;
          week = 1;
        }
        return WeekPoint(year, week, c);
      }(),
  ];
}

/// Counts the rounds marked as a possible increase, and how many really rose.
class _Flags {
  int rounds = 0, rose = 0, any = 0, anyRose = 0, used = 0, usedRose = 0;

  void add(List<WeekPoint> weeks, Forecast f) {
    const h = ForecastRules.horizon;
    final start = weeks.length - ForecastRules.testWeeks;
    double average(int from, int to) => mean([for (final w in weeks.sublist(from, to)) w.cases]);
    for (var i = start; i < weeks.length; i += h) {
      final before = average(i - ForecastRules.averageWeeks, i);
      final rise = mean(f.testChosen.sublist(i - start, i - start + h)) - before;
      final real = average(i, i + h) > before + 1e-9 ? 1 : 0;
      rounds++;
      rose += real;
      if (rise > 1e-9) {
        any++;
        anyRose += real;
      }
      if (rise > f.usualError + 1e-9) {
        used++;
        usedRose += real;
      }
    }
  }

  static String _share(int part, int of) => of == 0 ? '-' : '$part (${(100 * part / of).round()}%)';

  @override
  String toString() =>
      '$any | ${_share(anyRose, any)} | $used | ${_share(usedRose, used)} | $rounds | ${_share(rose, rounds)}';
}

void main() {
  final counts = readCounts(File(file).readAsStringSync());
  final ids = {for (final c in counts) c.$1}.toList()..sort();
  List<List<int>> series(String id) => [
    for (final c in counts)
      if (c.$1 == id) c.$2,
  ];
  String n(double v) => v.toStringAsFixed(2);

  final together = StringBuffer(), alone = StringBuffer(), learned = StringBuffer();
  final flagged = {
    for (final g in ['All barangays together', 'Each barangay']) g: _Flags(),
  };
  for (final id in ids) {
    final rows = series(id);
    final sum = points([for (var i = 0; i < rows.first.length; i++) rows.fold(0, (t, r) => t + r[i])]);
    final f = Forecast.of(sum)!;
    flagged['All barangays together']!.add(sum, f);
    together.writeln('| $id | ${n(f.maeBaseline)} | ${n(f.maeModel)} | ${f.method.label} |');
    learned.writeln('| $id | ${f.model.examples} | ${n(f.model.average)} | ${f.model.weights.map(n).join(' | ')} |');
    final all = [for (final r in rows) Forecast.of(points(r))!];
    for (final (i, r) in rows.indexed) {
      flagged['Each barangay']!.add(points(r), all[i]);
    }
    final wins = all.where((f) => f.method == ForecastMethod.linearRegression).length;
    alone.writeln(
      '| $id | $wins of ${all.length} | ${n(mean([for (final f in all) f.maeBaseline]))} '
      '| ${n(mean([for (final f in all) f.maeModel]))} |',
    );
  }
  final out =
      '''
# Test of the possible-trends forecast

**Simulated data · possible trend for staff review · not a diagnosis**

Made by `dart run tool/evaluate_forecast.dart`. Do not edit by hand.

- Data: `$file`, ${counts.first.$2.length} weeks, ${counts.length} barangay series.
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
## The "possible increase" mark, over the test rounds

How often the cases really rose above the ${ForecastRules.averageWeeks} weeks before, after a round was marked. The rule in use needs a rise above the
usual error of the chosen method; marking any rise at all is shown to compare. The usual error and the chosen method come from the
same test weeks, so real results would be a little lower.

| Series | Any rise: marked | really rose | Above the usual error (used): marked | really rose | All rounds | really rose |
|---|---|---|---|---|---|---|
${[for (final e in flagged.entries) '| ${e.key} | ${e.value} |'].join('\n')}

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
