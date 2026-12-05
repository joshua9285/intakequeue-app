import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/luisiana_shapes.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/simulated_data_label.dart';
import '../../data/models/forecast.dart';
import '../../data/models/reports.dart';
import '../../data/repositories/reports_source.dart';
import '../../core/constants.dart';
import '../reports/widgets/charts.dart';
import '../reports/widgets/report_document.dart';
import '../reports/widgets/report_export.dart';
import '../reports/widgets/report_page.dart';
import 'case_history.dart';
import 'trend_review.dart';
import 'trend_chart.dart';
import '../../core/widgets/paragraph.dart';

/// Possible disease trends (Fig. 19). Simulated data only, for staff to review.
/// No outbreak declaration, no alert, no patient prioritization.
class PredictionScreen extends StatefulWidget {
  const PredictionScreen({super.key, required this.source});

  final ReportsSource source;

  @override
  State<PredictionScreen> createState() => _PredictionScreenState();
}

class _PredictionScreenState extends State<PredictionScreen> {
  List<ReportData> _choices = const [];
  ReportData? _data;
  List<WeeklyCount>? _rows;
  String? _barangay, _category;
  bool _failed = false;
  int _request = 0;

  /// The trained forecasts, so that changing the choices or the window size does not train again.
  final _trained = <(String?, String), (List<WeekPoint>, Forecast?)>{};

  (List<WeekPoint>, Forecast?) _train(String category) => _trained.putIfAbsent((_barangay, category), () {
    final weeks = weeklySeries(_rows!, barangay: _barangay, category: category);
    return (weeks, Forecast.of(weeks));
  });

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _rows = null;
      _failed = false;
    });
    try {
      final choices = await widget.source.weeklyData();
      var data = choices.contains(_data) ? _data! : choices.first;
      var rows = await widget.source.weeklyCounts(data);
      // Until the pilot records have enough weeks, the page opens on a simulated dataset. A person can still pick
      // the pilot records, and sees plainly that there are not enough weeks yet.
      if (_data == null && !data.isSimulated && !_hasEnoughWeeks(rows)) {
        final simulated = choices.where((c) => c.isSimulated).firstOrNull;
        if (simulated != null) {
          data = simulated;
          rows = await widget.source.weeklyCounts(data);
        }
      }
      if (!mounted || request != _request) return;
      setState(() {
        _choices = choices;
        _data = data;
        _rows = rows;
        _trained.clear();
      });
    } on Object {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  static bool _hasEnoughWeeks(List<WeeklyCount> rows) => {for (final r in rows) r.category}.any(
    (c) => weeklySeries(rows, category: c).length >= ForecastRules.minWeeks,
  );

  /// "pilot records" or "simulated" in the words of a chart title.
  String get _kind => _data!.isSimulated ? 'simulated cases' : 'cases';

  List<String> get _categories => {for (final r in _rows ?? const <WeeklyCount>[]) r.category}.toList()..sort();

  /// What the CSV and the PDF both say, so the two files always agree.
  ReportDocument _document(String category, List<WeekPoint> weeks, Forecast f) {
    final test = weeks.length - ForecastRules.testWeeks;
    return ReportDocument(
      title: 'IntakeQueue possible disease trends',
      period: 'Weekly counts',
      dataName: _data!.name,
      simulated: _data!.isSimulated,
      banner: _data!.isSimulated ? null : AppText.pilotTrendLabel,
      notes: [
        'A possible trend for staff to review. It is not a diagnosis and not an outbreak declaration.',
        'The method with the lower error on the most recent weeks is used. Counts, not rates.',
        if (_hidden) 'Weekly counts below the privacy limit are hidden by the database, so these totals may be lower than the real number.',
      ],
      charts: [_chart(category, weeks, f)],
      facts: [
        ('Barangay', _barangay ?? 'All barangays'),
        ('Diagnosis category', category),
        ('Method used', f.method.label),
        ('Regression trained on (weeks)', f.model.examples),
        ('Average cases a week', f.model.average.toStringAsFixed(2)),
        for (final (i, name) in TrendModel.inputs.indexed) ('Weight: $name', f.model.weights[i].toStringAsFixed(4)),
        ('MAE, moving average', f.maeBaseline.toStringAsFixed(2)),
        ('MAE, linear regression', f.maeModel.toStringAsFixed(2)),
        ('Usual error of the ${ForecastRules.horizon}-week average', f.usualError.toStringAsFixed(2)),
        ('Possible increase (rise above the usual error)', f.isPossibleIncrease ? 'yes' : 'no'),
      ],
      tables: [
        ExportTable(
          heading: 'Forecast',
          columns: ['Weeks ahead', 'Forecast by ${f.method.label}'],
          rows: [
            for (final (i, v) in f.next.indexed) [i + 1, v.toStringAsFixed(2)],
          ],
        ),
        ExportTable(
          heading: 'Weekly $_kind and the forecasts tested on them',
          columns: ['Year', 'Week', 'Part', _data!.isSimulated ? 'Simulated cases' : 'Cases', 'Moving average', 'Linear regression'],
          rows: [
            for (final (i, w) in weeks.indexed)
              [
                w.year,
                w.week,
                i < test ? 'past' : 'test',
                w.cases,
                if (i >= test) ...[
                  f.testBaseline[i - test].toStringAsFixed(2),
                  f.testModel[i - test].toStringAsFixed(2),
                ],
              ],
          ],
          pdfLastRows: 26,
        ),
      ],
    );
  }

  Future<void> _export(ExportFormat format, String category, List<WeekPoint> weeks, Forecast f) => exportReport(
    context,
    doc: _document(category, weeks, f),
    fileName: 'intakequeue-possible-trend',
    format: format,
    log: (code) => widget.source.logExport('prediction', simulated: _data!.isSimulated, format: code),
  );

  bool get _hidden => (_rows ?? const <WeeklyCount>[]).any((r) => r.hidden);

  /// The named graph of one category: its weekly cases, then the forecast carried on from the last week.
  ExportChart _chart(String category, List<WeekPoint> weeks, Forecast f) {
    final recent = _recent(weeks);
    String label(int year, int week) => '$year W${'$week'.padLeft(2, '0')}';
    final last = recent.last;
    var monday = mondayOf(last.year, last.week);
    final ahead = <String>[];
    for (var i = 0; i < f.next.length; i++) {
      monday = DateTime(monday.year, monday.month, monday.day + 7);
      final (y, w) = isoWeekOf(monday);
      ahead.add(label(y, w));
    }
    final nulls = List<double?>.filled(recent.length - 1, null);
    return ExportChart(
      title: 'Weekly $_kind and forecast: $category, ${_barangay ?? 'All barangays'}',
      note: 'Last ${recent.length} weeks, then the next ${f.next.length} weeks by ${f.method.label.toLowerCase()}. '
          'A possible trend for staff review, not a diagnosis.',
      unit: _kind,
      xLabels: [for (final w in recent) label(w.year, w.week), ...ahead],
      series: [
        ChartSeries(_data!.isSimulated ? 'Simulated cases' : 'Cases', [
          for (final w in recent) w.cases.toDouble(),
          for (final _ in ahead) null,
        ]),
        ChartSeries('Forecast', [...nulls, last.cases.toDouble(), ...f.next], forecast: true),
      ],
    );
  }

  /// One summary table and one named graph for every category, for a report of the whole RHU.
  ReportDocument _allCategories(List<String> categories) {
    final rows = <List<Object?>>[];
    final charts = <ExportChart>[];
    for (final c in categories) {
      final (weeks, f) = _train(c);
      if (f == null) {
        rows.add([c, 'Not enough weeks', null, null, null]);
        continue;
      }
      rows.add([
        c,
        f.method.label,
        f.recentAverage.round(),
        f.next.fold<double>(0, (a, b) => a + b).round(),
        f.isPossibleIncrease ? 'yes' : 'no',
      ]);
      charts.add(_chart(c, weeks, f));
    }
    return ReportDocument(
      title: 'IntakeQueue possible disease trends, every category',
      period: 'Weekly counts',
      dataName: _data!.name,
      simulated: _data!.isSimulated,
      banner: _data!.isSimulated ? null : AppText.pilotTrendLabel,
      notes: [
        'Possible trends for staff to review. Not a diagnosis and not an outbreak declaration. Counts, not rates.',
        if (_hidden) 'Weekly counts below the privacy limit are hidden by the database, so these totals may be lower than the real number.',
      ],
      facts: [('Barangay', _barangay ?? 'All barangays')],
      charts: charts,
      tables: [
        ExportTable(
          heading: 'Summary',
          columns: ['Diagnosis category', 'Method used', 'Cases a week (last ${ForecastRules.averageWeeks} weeks)', 'Cases expected in the next ${ForecastRules.horizon} weeks', 'Possible increase'],
          rows: rows,
        ),
      ],
    );
  }

  Future<void> _exportAll(ExportFormat format, List<String> categories) => exportReport(
    context,
    doc: _allCategories(categories),
    fileName: 'intakequeue-possible-trends-all',
    format: format,
    log: (code) => widget.source.logExport(
      'prediction',
      simulated: _data!.isSimulated,
      format: code,
      filters: const {'kind': 'all_categories'},
    ),
  );

  List<String> _flagged(List<String> categories) => [
    for (final c in categories)
      if (_train(c).$2?.isPossibleIncrease ?? false) c,
  ];

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final categories = _categories;
    final category = categories.contains(_category) ? _category : categories.firstOrNull;
    final (weeks, forecast) = rows == null || category == null ? (const <WeekPoint>[], null) : _train(category);

    return ReportPage(
      title: 'Possible disease trends',
      subtitle: 'Weekly cases by barangay and category, with a forecast for staff to review.',
      actions: [
        ...exportButtons(enabled: forecast != null, onExport: (format) => _export(format, category!, weeks, forecast!)),
        OutlinedButton.icon(
          onPressed: forecast == null ? null : () => _exportAll(ExportFormat.pdf, categories),
          icon: const Icon(Icons.library_books_outlined),
          label: const Text('Every category (PDF)'),
        ),
      ],
      // Diagnosis categories have long names, such as "Acute Respiratory Infection (<5 years old)".
      filterShares: const [1, 2, 1],
      filters: [
        AppDropdown<String>(
          key: ValueKey(('barangay', _barangay)),
          label: 'Barangay',
          value: _barangay ?? '',
          items: [
            ('', 'All barangays'),
            for (final b in luisianaBarangays) (b.name, b.name),
            (outsideLuisiana, outsideLuisiana),
          ],
          onChanged: (b) => setState(() => _barangay = b == '' ? null : b),
        ),
        AppDropdown<String>(
          key: ValueKey(('category', category, categories.length)),
          label: 'Diagnosis category',
          value: category,
          items: [for (final c in categories) (c, c)],
          onChanged: (c) => setState(() => _category = c),
        ),
        AppDropdown<ReportData>(
          key: ValueKey((_data, _choices.length)),
          label: 'Data',
          value: _data,
          items: [for (final c in _choices) (c, c.name)],
          onChanged: (d) {
            _data = d;
            _load();
          },
        ),
      ],
      children: [
        Align(alignment: Alignment.centerLeft, child: SimulatedDataLabel(pilot: _data?.isSimulated == false)),
        const SizedBox(height: 16),
        if (_failed)
          ReportMessage(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load the trend',
            message: 'Check the internet connection, then try again.',
            action: FilledButton(onPressed: _load, child: const Text('Try again')),
          )
        else if (rows == null)
          const ReportLoading()
        else if (forecast == null)
          ReportMessage(
            icon: Icons.hourglass_empty,
            title: 'Not enough data; no prediction',
            message: 'At least ${ForecastRules.minWeeks} weeks are needed. This dataset has ${weeks.length}.',
          )
        else ...[
          if (_hidden) ...[
            const ReportNotice(
              icon: Icons.visibility_off_outlined,
              text:
                  'Weekly counts below the privacy limit are hidden by the database, so these totals may be lower than the real number.',
            ),
            const SizedBox(height: 12),
          ],
          // One category at a time: choose it in "Diagnosis category". The others are only named here.
          if (_flagged(categories) case final flagged when flagged.isNotEmpty) ...[
            ReportNotice(
              icon: Icons.trending_up,
              text:
                  'A possible increase is flagged in ${flagged.length} of ${categories.length} categories: ${flagged.join(', ')}. '
                  'Choose a category above to see its graph.',
            ),
            const SizedBox(height: 12),
          ],
          _Result(
            category: category!,
            barangay: _barangay,
            weeks: weeks,
            forecast: forecast,
            kind: _kind,
            chartTitle: 'Weekly $_kind and forecast: $category, ${_barangay ?? 'All barangays'}',
          ),
          const SizedBox(height: 16),
          TrendReviewPanel(
            source: widget.source,
            data: _data!,
            category: category,
            barangay: _barangay,
            forecast: forecast,
          ),
          const SizedBox(height: 16),
          ReportRow(
            _Comparison(forecast),
            ReportRow(_Learned(forecast.model), const _Steps(), breakAt: 560),
            flex: const (1, 2),
            breakAt: 1000,
          ),
          const SizedBox(height: 16),
          CaseHistory(
            key: ValueKey((_data, _barangay, category)),
            source: widget.source,
            data: _data!,
            barangay: _barangay,
            category: category,
            weeks: weeks,
            byCategory: {for (final c in categories) c: _train(c).$1},
          ),
          const SizedBox(height: 16),
          _Weeks(weeks, forecast),
        ],
      ],
    );
  }
}

/// "1 case", "2.4 cases": one decimal below 10, whole numbers above.
String _cases(double v) {
  final shown = v < 10 ? v.toStringAsFixed(1) : '${v.round()}';
  return '$shown ${shown == '1' || shown == '1.0' ? 'case' : 'cases'}';
}

/// Weeks drawn. The model is trained on all of them.
const _shownWeeks = 104;

List<WeekPoint> _recent(List<WeekPoint> weeks) => weeks.sublist(math.max(0, weeks.length - _shownWeeks));

class _Result extends StatelessWidget {
  const _Result({
    required this.category,
    required this.barangay,
    required this.weeks,
    required this.forecast,
    required this.kind,
    required this.chartTitle,
  });

  final String kind, chartTitle;
  final String category;
  final String? barangay;
  final List<WeekPoint> weeks;
  final Forecast forecast;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final f = forecast, up = f.isPossibleIncrease, amber = forecastColor(context);
    return ReportPanel(
      title: category,
      note: '${barangay ?? 'All barangays'}, $kind per week, last $_shownWeeks weeks',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(up ? Icons.trending_up : Icons.trending_flat, size: 34, color: up ? amber : scheme.primary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        up
                            ? 'Possible increasing trend, for review'
                            : f.rise > 1e-9
                            ? 'No clear increase in the forecast'
                            : 'No increase in the forecast',
                        style: text.headlineSmall,
                      ),
                      // Cases are whole people: forecasts in whole numbers. The error keeps one decimal so a
                      // rise and the error it is compared with never look the same when they are not.
                      Paragraph(
                        'Next ${ForecastRules.horizon} weeks: about ${plural(f.nextAverage.round(), 'case')} a week, '
                        '${f.next.fold<double>(0, (a, b) => a + b).round()} in all. '
                        'Last ${ForecastRules.averageWeeks} weeks: about ${f.recentAverage.round()} a week.',
                        style: text.bodyLarge,
                      ),
                      if (f.rise > 1e-9)
                        Paragraph(
                          'That is about ${_cases(f.rise)} more a week. In the test, a ${ForecastRules.horizon}-week '
                          'average was usually off by ${_cases(f.usualError)}, so this rise '
                          '${up ? 'is more than that.' : 'is within that and may be chance.'}',
                          style: text.bodyMedium,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 20,
            runSpacing: 4,
            children: [
              _key(context, scheme.primary, kind == 'cases' ? 'Cases' : 'Simulated cases', dashed: false),
              _key(context, amber, 'Forecast (${f.method.label.toLowerCase()})', dashed: true),
            ],
          ),
          const SizedBox(height: 8),
          Text(chartTitle, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          TrendChart(
            key: ValueKey((category, barangay)),
            weeks: _recent(weeks),
            forecast: f,
            height: MediaQuery.sizeOf(context).width < 1250 ? 340 : 446,
          ),
        ],
      ),
    );
  }

  Widget _key(BuildContext context, Color color, String label, {required bool dashed}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < (dashed ? 3 : 1); i++) ...[
        Container(width: dashed ? 6 : 24, height: 3, color: color),
        if (dashed && i < 2) const SizedBox(width: 3),
      ],
      const SizedBox(width: 8),
      Flexible(child: Paragraph(label, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

/// The error of each method on the test weeks. The shorter bar is the method used.
class _Comparison extends StatelessWidget {
  const _Comparison(this.forecast);

  final Forecast forecast;

  @override
  Widget build(BuildContext context) {
    final f = forecast;
    final most = math.max(0.01, math.max(f.maeBaseline, f.maeModel));
    final scheme = Theme.of(context).colorScheme;
    Widget row(ForecastMethod m, double mae) => BarRow(
      name: m == f.method ? '${m.label} (used)' : m.label,
      value: mae.toStringAsFixed(1),
      share: mae / most,
      selected: m == f.method,
      color: m == f.method ? scheme.primary : scheme.outline,
    );
    return ReportPanel(
      title: 'Which method was closer',
      note:
          'How many cases a week each method was off, on average, in the last ${ForecastRules.testWeeks} weeks '
          '(mean absolute error). Lower is better.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(ForecastMethod.movingAverage, f.maeBaseline),
          row(ForecastMethod.linearRegression, f.maeModel),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Paragraph(
              f.method == ForecastMethod.linearRegression
                  ? 'Linear regression was closer, so it makes the forecast.'
                  : 'Linear regression was not closer, so the simpler moving average makes the forecast.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// The trained weights: how much each input moves the forecast.
class _Learned extends StatelessWidget {
  const _Learned(this.model);

  final TrendModel model;

  @override
  Widget build(BuildContext context) {
    final inputs = [
      for (var i = 0; i < 3; i++) (TrendModel.inputs[i], model.weights[i]),
      ('Time of year', model.seasonWeight),
    ];
    final most = math.max(0.01, inputs.map((i) => i.$2.abs()).reduce(math.max));
    String amount(String name, double v) =>
        '${name == 'Time of year' ? '±' : (v < 0 ? '−' : '+')}${v.abs().toStringAsFixed(1)}';
    return ReportPanel(
      title: 'What the model learned',
      note:
          'Linear regression trained on ${model.examples} weeks. Cases a week it adds when that input is higher '
          'than usual.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (name, v) in inputs)
            BarRow(
              name: name,
              value: amount(name, v),
              share: v.abs() / most,
              color: v < 0 ? Theme.of(context).colorScheme.outline : null,
            ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Paragraph(
              'It starts from the average of about ${model.average.round()} cases a week, then adds these. '
              'The time of year raises or lowers it by up to ${model.seasonWeight.abs().toStringAsFixed(1)}, '
              'depending on the season.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// How the forecast is made, in order.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final steps = [
      'Keep the last ${ForecastRules.testWeeks} weeks aside as a test.',
      'Train the linear regression on the weeks before them. It learns from the recent weeks and the time of year.',
      'Test it and the ${ForecastRules.averageWeeks}-week moving average: ${ForecastRules.testRounds} rounds of ${ForecastRules.horizon} weeks each.',
      'Use the method with the lower error, trained again on all weeks, to forecast the next ${ForecastRules.horizon}.',
      'Mark a possible increase only when the rise is more than the usual error of that method in the test.',
    ];
    return ReportPanel(
      title: 'How it was computed',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.primary, width: 2),
                    ),
                    child: Paragraph('${i + 1}', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700, height: 1)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Paragraph(s, style: text.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The numbers behind the chart.
class _Weeks extends StatelessWidget {
  const _Weeks(this.weeks, this.forecast);

  final List<WeekPoint> weeks;
  final Forecast forecast;

  @override
  Widget build(BuildContext context) {
    final test = weeks.length - ForecastRules.testWeeks;
    final from = math.max(0, weeks.length - ForecastRules.testWeeks);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        title: const Text('Show the numbers'),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        children: [
          ReportTable(
            columns: const ['Week', 'Simulated cases', 'Moving average', 'Linear regression'],
            rows: [
              for (var i = from; i < weeks.length; i++)
                [
                  'Week ${weeks[i].week}, ${weeks[i].year}',
                  '${weeks[i].cases}',
                  i < test ? '' : '${forecast.testBaseline[i - test].round()}',
                  i < test ? '' : '${forecast.testModel[i - test].round()}',
                ],
              for (final (i, v) in forecast.next.indexed)
                [
                  '${plural(i + 1, 'week')} ahead',
                  '',
                  forecast.method == ForecastMethod.movingAverage ? '${v.round()}' : '',
                  forecast.method == ForecastMethod.linearRegression ? '${v.round()}' : '',
                ],
            ],
          ),
        ],
      ),
    );
  }
}
