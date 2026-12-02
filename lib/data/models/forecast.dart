/// Possible-trend forecast (Fig. 19): a moving-average baseline against a straight line (linear regression).
/// Simple on purpose, so that every number can be worked out by hand at the defense.
enum ForecastMethod {
  movingAverage('Moving average'),
  linearRegression('Linear regression');

  const ForecastMethod(this.label);
  final String label;
}

/// Set by the researchers.
abstract final class ForecastRules {
  /// Fewer weeks than this: no prediction.
  static const minWeeks = 16;

  /// Most recent weeks kept aside to test both methods.
  static const testWeeks = 4;

  /// Weeks forecast.
  static const horizon = 4;

  /// Weeks averaged by the baseline, and "the recent average" the forecast is compared with.
  static const averageWeeks = 4;

  /// Weeks the line is fitted on.
  static const lineWeeks = 12;
}

class Forecast {
  const Forecast({
    required this.testBaseline,
    required this.testModel,
    required this.maeBaseline,
    required this.maeModel,
    required this.next,
    required this.recentAverage,
  });

  /// Both methods' forecasts of the held-out weeks.
  final List<double> testBaseline, testModel;

  /// Mean absolute error of each on those weeks.
  final double maeBaseline, maeModel;

  /// Forecast of the coming weeks by the chosen method, refitted on all weeks.
  final List<double> next;
  final double recentAverage;

  /// The simpler baseline wins ties.
  ForecastMethod get method => maeModel < maeBaseline ? ForecastMethod.linearRegression : ForecastMethod.movingAverage;

  List<double> get testChosen => method == ForecastMethod.linearRegression ? testModel : testBaseline;

  double get nextAverage => _mean(next);

  /// A possible increase for staff to review, nothing more.
  bool get isPossibleIncrease => nextAverage > recentAverage + 1e-9;

  /// Null when there are too few weeks.
  static Forecast? of(List<num> cases) {
    if (cases.length < ForecastRules.minWeeks) return null;
    const n = ForecastRules.testWeeks;
    final train = cases.sublist(0, cases.length - n), test = cases.sublist(cases.length - n);
    final baseline = movingAverage(train, n), model = line(train, n);
    final maeB = mae(test, baseline), maeM = mae(test, model);
    return Forecast(
      testBaseline: baseline,
      testModel: model,
      maeBaseline: maeB,
      maeModel: maeM,
      next: maeM < maeB ? line(cases, ForecastRules.horizon) : movingAverage(cases, ForecastRules.horizon),
      recentAverage: _mean(_last(cases, ForecastRules.averageWeeks)),
    );
  }

  /// The average of the last weeks, repeated.
  static List<double> movingAverage(List<num> cases, int weeks) =>
      List.filled(weeks, _mean(_last(cases, ForecastRules.averageWeeks)));

  /// Least-squares line through the last weeks, continued. Cases cannot go below zero.
  static List<double> line(List<num> cases, int weeks) {
    final y = _last(cases, ForecastRules.lineWeeks);
    final mx = (y.length - 1) / 2, my = _mean(y);
    var top = 0.0, bottom = 0.0;
    for (var x = 0; x < y.length; x++) {
      top += (x - mx) * (y[x] - my);
      bottom += (x - mx) * (x - mx);
    }
    final slope = bottom == 0 ? 0.0 : top / bottom;
    return [for (var i = 0; i < weeks; i++) (my + slope * (y.length + i - mx)).clamp(0.0, double.infinity).toDouble()];
  }

  static double mae(List<num> actual, List<double> forecast) =>
      _mean([for (var i = 0; i < actual.length; i++) (actual[i] - forecast[i]).abs()]);

  static List<num> _last(List<num> v, int n) => v.length <= n ? v : v.sublist(v.length - n);
  static double _mean(List<num> v) => v.fold<double>(0, (a, b) => a + b) / v.length;
}
