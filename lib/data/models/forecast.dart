import 'dart:math' as math;

import 'reports.dart';

/// Possible-trend forecast (Fig. 19): a moving-average baseline against a linear regression that is trained
/// on past weeks (supervised machine learning). Linear, so that every weight can be explained at the defense.
enum ForecastMethod {
  movingAverage('Moving average'),
  linearRegression('Linear regression');

  const ForecastMethod(this.label);
  final String label;
}

/// Set by the researchers.
abstract final class ForecastRules {
  /// Fewer weeks than this: no prediction. Two years to train on and one to test.
  static const minWeeks = 156;

  /// Weeks forecast.
  static const horizon = 4;

  /// Tests on the most recent weeks; each forecasts [horizon] weeks. Thirteen make a whole year, every season.
  static const testRounds = 13;

  /// Most recent weeks kept aside to test both methods. The regression is not trained on them.
  static const testWeeks = testRounds * horizon;

  /// Weeks averaged by the baseline, and "the recent average" the forecast is compared with.
  static const averageWeeks = 4;

  /// Keeps the learned weights small, so the model follows chance ups and downs less (ridge).
  static const penalty = 1.0;
}

/// A linear regression trained on weekly counts.
class TrendModel {
  const TrendModel._(this.weights, this._means, this._spreads, this.average, this.examples);

  /// What the model looks at to forecast a week.
  static const inputs = [
    'Cases 1 week before',
    'Cases 2 weeks before',
    'Average of the 4 weeks before',
    'Time of year (sine)',
    'Time of year (cosine)',
  ];
  static const _before = ForecastRules.averageWeeks;

  /// Learned: the change in cases when an input is one standard deviation above its average.
  final List<double> weights;
  final List<double> _means, _spreads;

  /// Average cases a week in training: the forecast when every input is at its average.
  final double average;

  /// Weeks it was trained on.
  final int examples;

  /// Strength of the time of year: its two inputs together.
  double get seasonWeight => math.sqrt(weights[3] * weights[3] + weights[4] * weights[4]);

  static List<double> _inputs(List<num> past, int week) {
    final n = past.length, angle = 2 * math.pi * week / 52;
    return [
      past[n - 1].toDouble(),
      past[n - 2].toDouble(),
      mean(past.sublist(n - _before)),
      math.sin(angle),
      math.cos(angle),
    ];
  }

  /// Learns the weights that make the squared error on the training weeks smallest.
  static TrendModel train(List<WeekPoint> weeks) {
    final cases = [for (final w in weeks) w.cases];
    final x = [for (var i = _before; i < weeks.length; i++) _inputs(cases.sublist(0, i), weeks[i].week)];
    final y = cases.sublist(_before), average = mean(y), k = inputs.length;

    // Put every input on the same scale, so that the weights can be compared.
    final means = [
      for (var j = 0; j < k; j++) mean([for (final r in x) r[j]]),
    ];
    final spreads = [
      for (var j = 0; j < k; j++)
        math.max(1e-9, math.sqrt(mean([for (final r in x) (r[j] - means[j]) * (r[j] - means[j])]))),
    ];
    final z = [
      for (final r in x) [for (var j = 0; j < k; j++) (r[j] - means[j]) / spreads[j]],
    ];

    // Normal equations of ridge regression: (Z'Z + penalty) weights = Z'y.
    final a = [
      for (var i = 0; i < k; i++)
        [
          for (var j = 0; j < k; j++) z.fold<double>(i == j ? ForecastRules.penalty : 0, (t, r) => t + r[i] * r[j]),
          [for (var n = 0; n < z.length; n++) z[n][i] * (y[n] - average)].fold<double>(0, (t, v) => t + v),
        ],
    ];
    return TrendModel._(_solve(a), means, spreads, average, x.length);
  }

  /// Gaussian elimination. Each row is the left side, then the right side. The penalty keeps it solvable.
  static List<double> _solve(List<List<double>> a) {
    final n = a.length;
    for (var i = 0; i < n; i++) {
      for (var r = i + 1; r < n; r++) {
        final f = a[r][i] / a[i][i];
        for (var c = i; c <= n; c++) {
          a[r][c] -= f * a[i][c];
        }
      }
    }
    final out = List.filled(n, 0.0);
    for (var i = n - 1; i >= 0; i--) {
      var v = a[i][n];
      for (var c = i + 1; c < n; c++) {
        v -= a[i][c] * out[c];
      }
      out[i] = v / a[i][i];
    }
    return out;
  }

  /// Forecasts the weeks after [weeks]. Each forecast is used as the past of the next one.
  List<double> forecast(List<WeekPoint> weeks, int horizon) {
    final past = <num>[for (final w in weeks) w.cases];
    for (var h = 1; h <= horizon; h++) {
      final x = _inputs(past, weeks.last.week + h);
      var v = average;
      for (var j = 0; j < x.length; j++) {
        v += weights[j] * (x[j] - _means[j]) / _spreads[j];
      }
      past.add(math.max(0.0, v)); // cases cannot go below zero
    }
    return [for (final v in past.sublist(weeks.length)) v.toDouble()];
  }
}

class Forecast {
  const Forecast({
    required this.testBaseline,
    required this.testModel,
    required this.maeBaseline,
    required this.maeModel,
    required this.usualError,
    required this.model,
    required this.next,
    required this.recentAverage,
  });

  /// Both methods' forecasts of the held-out weeks.
  final List<double> testBaseline, testModel;

  /// Mean absolute error of each on those weeks.
  final double maeBaseline, maeModel;

  /// How far the chosen method's [ForecastRules.horizon]-week average usually was from the real one, over the test
  /// rounds.
  final double usualError;

  /// The regression trained again on all weeks.
  final TrendModel model;

  /// Forecast of the coming weeks by the chosen method.
  final List<double> next;
  final double recentAverage;

  /// The method with the lower error. The simpler baseline wins ties.
  static ForecastMethod choose(double maeBaseline, double maeModel) =>
      maeModel < maeBaseline - 1e-9 ? ForecastMethod.linearRegression : ForecastMethod.movingAverage;

  ForecastMethod get method => choose(maeBaseline, maeModel);

  List<double> get testChosen => method == ForecastMethod.linearRegression ? testModel : testBaseline;

  double get nextAverage => mean(next);

  double get rise => nextAverage - recentAverage;

  /// A possible increase for staff to review, nothing more. A rise smaller than the usual error may be chance.
  bool get isPossibleIncrease => rise > usualError + 1e-9;

  /// Null when there are too few weeks.
  static Forecast? of(List<WeekPoint> weeks) {
    if (weeks.length < ForecastRules.minWeeks) return null;
    const h = ForecastRules.horizon;
    final start = weeks.length - ForecastRules.testWeeks;
    final trained = TrendModel.train(weeks.sublist(0, start));
    final testBaseline = <double>[], testModel = <double>[];
    for (var i = start; i < weeks.length; i += h) {
      final past = weeks.sublist(0, i);
      testBaseline.addAll(movingAverage(past, h));
      testModel.addAll(trained.forecast(past, h));
    }
    final actual = [for (final w in weeks.sublist(start)) w.cases];
    final maeB = mae(actual, testBaseline), maeM = mae(actual, testModel);
    final model = TrendModel.train(weeks);
    final useModel = choose(maeB, maeM) == ForecastMethod.linearRegression;
    return Forecast(
      testBaseline: testBaseline,
      testModel: testModel,
      maeBaseline: maeB,
      maeModel: maeM,
      usualError: averageError(actual, useModel ? testModel : testBaseline),
      model: model,
      next: useModel ? model.forecast(weeks, h) : movingAverage(weeks, h),
      recentAverage: movingAverage(weeks, 1).first,
    );
  }

  /// The average of the last weeks, repeated.
  static List<double> movingAverage(List<WeekPoint> weeks, int horizon) =>
      List.filled(horizon, mean([for (final w in weeks.sublist(weeks.length - ForecastRules.averageWeeks)) w.cases]));

  /// Mean absolute error of the average of each test round.
  static double averageError(List<num> actual, List<double> forecast) {
    const h = ForecastRules.horizon;
    return mean([
      for (var i = 0; i < actual.length; i += h)
        (mean(actual.sublist(i, i + h)) - mean(forecast.sublist(i, i + h))).abs(),
    ]);
  }

  static double mae(List<num> actual, List<double> forecast) =>
      mean([for (var i = 0; i < actual.length; i++) (actual[i] - forecast[i]).abs()]);
}

double mean(List<num> v) => v.fold<double>(0, (a, b) => a + b) / v.length;
