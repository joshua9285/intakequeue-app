import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../data/models/reports.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/repositories/reports_source.dart';
import '../widgets/charts.dart';
import '../widgets/report_page.dart';
import '../widgets/who_filter.dart';
import 'report_pack.dart';
import '../widgets/report_document.dart';
import '../widgets/report_export.dart';
import 'compare_years.dart';
import 'pilot_summary.dart';
import 'station_journey.dart';

/// Dashboard (Fig. 18): patient volume and waiting time, by day, service and station.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.source});

  final ReportsSource source;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // The last 30 days, like the barangay map: "Today" is empty on weekends and before the first patient.
  DateSpan _span = DateSpan.of(Period.month);
  ReportData _data = ReportData.pilot;
  List<ReportData> _choices = const [ReportData.pilot];
  List<StationInfo> _stations = const [];
  List<VisitRecord>? _visits;

  /// Simulated data comes already added up, so a filter asks the database again.
  DashboardFigures? _simulated;
  List<MonthCount> _months = const [];
  Grain? _grain;
  int? _noShows;
  String? _service, _station;
  ReportWho _who = ReportWho.everyone;

  /// Minutes from arrival to finished that the RHU wants to stay under. Chosen on this page; not a rule of the system.
  int _target = 120;
  DataQuality? _quality;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _visits = null;
      _simulated = null;
      _failed = false;
    });
    try {
      final data = _data;
      final stations = await widget.source.stations();
      final (choices, visits, simulated, months, noShows, quality) = await (
        widget.source.visitData(),
        data.isSimulated
            ? Future.value(const <VisitRecord>[])
            : widget.source.visits(_span.from, _span.to, data, who: _who),
        data.isSimulated
            ? widget.source.simulatedFigures(
                _span.from,
                _span.to,
                data,
                [
                  for (final s in stations)
                    if (_station == null || s.id == _station) s,
                ],
                service: _service,
                station: _station,
                who: _who,
              )
            : Future<DashboardFigures?>.value(),
        widget.source.months(data),
        widget.source.noShows(_span.from, _span.to, data),
        // A missing check must not stop the dashboard.
        widget.source.dataQuality(_span.from, _span.to, data).then<DataQuality?>((q) => q, onError: (_) => null),
      ).wait;
      if (!mounted || request != _request) return;
      setState(() {
        _choices = choices;
        _stations = stations;
        _visits = visits;
        _simulated = simulated;
        _months = months;
        _noShows = noShows;
        _quality = quality;
        if (!data.isSimulated && !visits.any((v) => v.serviceId == _service)) _service = null;
      });
    } on Object {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  void _show(DateSpan span) {
    _span = span;
    _grain = null;
    _load();
  }

  void _changeWho(ReportWho who) {
    if (who == _who) return;
    _who = who;
    _load();
  }

  void _filter(VoidCallback change) {
    setState(change);
    if (_data.isSimulated) _load();
  }

  /// Days of the chart; a year or more is added up.
  Grain get _shownGrain =>
      _grain ??
      (_span.period == Period.year || _span.period == Period.all
          ? Grain.month
          : switch (_span.to.difference(_span.from).inDays) {
              <= 31 => Grain.day,
              <= 200 => Grain.week,
              _ => Grain.month,
            });

  DashboardFigures get _figures {
    if (_simulated case final figures?) return figures;
    // A visit counts at a station once the patient got there.
    bool there(VisitRecord v) =>
        v.steps.any((s) => s.stationId == _station && !const {'pending', 'not_needed', 'cancelled'}.contains(s.status));
    return DashboardFigures(
      [
        for (final v in _visits!)
          if ((_service == null || v.serviceId == _service) && (_station == null || there(v))) v,
      ],
      [
        for (final s in _stations)
          if (_station == null || s.id == _station) s,
      ],
      _span.from,
      _span.to,
    );
  }

  String? _serviceName(DashboardFigures f) => f.services.where((s) => s.$1 == _service).firstOrNull?.$2;

  /// What the CSV and the PDF both say, so the two files always agree.
  ReportDocument _document() {
    final f = _figures;
    final years = _months.isEmpty ? const <List<Object?>>[] : yearRows(_months, total: 'All services');
    return ReportDocument(
      title: 'IntakeQueue dashboard',
      period: _span.label,
      dataName: _data.name,
      simulated: _data.isSimulated,
      notes: [
        'Wait is from joining the line to being called. Emergencies and outage records are not timed.',
        if (!_who.isEveryone) 'Only patients counted by the Sex and Age group filters. No-show bookings are left out.',
      ],
      facts: [
        ('Service', _service == null ? 'All services' : _serviceName(f)),
        ('Station', _station == null ? 'All stations' : _stations.where((s) => s.id == _station).firstOrNull?.name),
        ('Sex', _who.sex?.label ?? 'All'),
        ('Age group', _who.ageGroup?.label ?? 'All ages'),
        ('Patients', f.patients),
        ('Booked', f.booked),
        ('Walk-in', f.walkIns),
        ('Average queue wait (min)', f.averageWait?.toStringAsFixed(1)),
        ('Average total time (min)', f.averageTotal?.toStringAsFixed(1)),
        if (f.withinTarget(_target).$2 > 0) ('Finished within $_target minutes of arrival', _targetText(f)),
      ],
      tables: [
        ExportTable(
          heading: 'Figures by station',
          columns: const ['Station', 'Served', 'Average wait (min)', 'Average service (min)', 'Skipped or not served'],
          rows: [
            for (final s in f.stations)
              [s.station.name, s.served, s.wait?.toStringAsFixed(1), s.service?.toStringAsFixed(1), s.unserved],
          ],
        ),
        ExportTable(
          heading: 'Patients per day',
          columns: const ['Date', 'Patients'],
          rows: [
            for (final (d, n) in f.byDay) [Fmt.date(d), n],
          ],
          pdfLastRows: 31,
        ),
        if (!_span.isOneDay)
          ExportTable(
            heading: 'Patients by day of the week',
            columns: const ['Day', 'Patients', 'On a day with patients (average)'],
            rows: [
              for (final d in f.byWeekday) [d.name, d.patients, d.average?.toStringAsFixed(1)],
            ],
          ),
        if (_quality case final q?)
          ExportTable(
            heading: 'What is missing from the records',
            columns: const ['Item', 'Count', 'Out of'],
            rows: _qualityRows(q),
          ),
        if (years.isNotEmpty) ExportTable(heading: 'Compare the years', columns: years.first, rows: years.sublist(1)),
        ExportTable(
          heading: 'Services availed',
          columns: const ['Service', 'Patients'],
          rows: [
            for (final (s, n) in f.byService) [s, n],
          ],
        ),
        ExportTable(
          heading: 'Reported separately',
          columns: const ['Kind', 'Count'],
          rows: [
            for (final (name, n) in _separate(f)) [name, n],
          ],
        ),
      ],
    );
  }

  Future<void> _export(ExportFormat format) => exportReport(
    context,
    doc: _document(),
    fileName: 'intakequeue-dashboard-${_span.from.toIso8601String().substring(0, 10)}',
    format: format,
    log: (code) => widget.source.logExport(
      'operational',
      from: _span.from,
      to: _span.to,
      simulated: _data.isSimulated,
      format: code,
      filters: _who.isEveryone ? const {} : _who.logged,
    ),
  );

  /// "74 of 90 (82%)".
  String _targetText(DashboardFigures f) {
    final (within, finished) = f.withinTarget(_target);
    return finished == 0
        ? 'No finished visit with a time'
        : '$within of $finished (${(100 * within / finished).round()}%)';
  }

  List<List<Object?>> _qualityRows(DataQuality q) => [
    ['Visits without a barangay', q.noBarangay, q.visits],
    ['Finished steps with a missing time', q.stepsMissingTimes, null],
    if (q.withoutDiagnosis != null) ['Consultations without a diagnosis category', q.withoutDiagnosis, q.consultations],
  ];

  /// The multi-page report for a month, quarter or year, for the whole RHU: the filters on this page do not apply.
  Future<void> _exportPack() async {
    final data = _data, span = _span, source = widget.source;
    final role = SessionScope.of(context).snapshot.role;
    final canSeeDiagnoses = role == StaffRole.healthWorker || role == StaffRole.admin;
    final DashboardFigures figures;
    if (data.isSimulated) {
      figures = await source.simulatedFigures(span.from, span.to, data, _stations);
    } else {
      figures = DashboardFigures(await source.visits(span.from, span.to, data), _stations, span.from, span.to);
    }
    final (noShows, outages, barangays) = await (
      source.noShows(span.from, span.to, data),
      source.outages(span.from, span.to, data),
      source.barangayCounts(span.from, span.to, data),
    ).wait;
    // Without the right to see diagnosis categories, or when they cannot be loaded, the pack leaves that table out.
    final List<DiagnosisCount>? diagnoses = canSeeDiagnoses
        ? await source
              .diagnosisCounts(span.from, span.to, data)
              .then<List<DiagnosisCount>?>((d) => d, onError: (_) => null)
        : null;
    final quality = await source
        .dataQuality(span.from, span.to, data)
        .then<DataQuality?>((q) => q, onError: (_) => null);
    if (!mounted) return;
    await exportReport(
      context,
      doc: reportPack(
        figures: figures,
        period: span.label,
        dataName: data.name,
        simulated: data.isSimulated,
        targetMinutes: _target,
        months: _months,
        barangays: barangays,
        diagnoses: diagnoses,
        quality: quality,
        noShows: noShows,
        outages: outages,
      ),
      fileName: 'intakequeue-report-pack-${span.from.toIso8601String().substring(0, 10)}',
      format: ExportFormat.pdf,
      log: (code) => source.logExport(
        'operational',
        from: span.from,
        to: span.to,
        simulated: data.isSimulated,
        format: code,
        filters: const {'kind': 'report_pack'},
      ),
    );
  }

  /// The one-page summary for the whole RHU: the service, station, sex and age filters do not apply to it.
  Future<void> _exportPilotSummary() async {
    final data = _data;
    final DashboardFigures figures;
    if (data.isSimulated) {
      // The figures on screen may be filtered; the summary asks again for all services and stations.
      figures = await widget.source.simulatedFigures(_span.from, _span.to, data, _stations);
    } else {
      figures = DashboardFigures(
        _who.isEveryone ? _visits! : await widget.source.visits(_span.from, _span.to, data),
        _stations,
        _span.from,
        _span.to,
      );
    }
    final (noShows, outages) = await (
      widget.source.noShows(_span.from, _span.to, data),
      widget.source.outages(_span.from, _span.to, data),
    ).wait;
    if (!mounted) return;
    await exportReport(
      context,
      doc: pilotSummary(
        figures: figures,
        period: _span.label,
        dataName: data.name,
        simulated: data.isSimulated,
        noShows: noShows,
        outages: outages,
      ),
      fileName: 'intakequeue-pilot-summary-${_span.from.toIso8601String().substring(0, 10)}',
      format: ExportFormat.pdf,
      log: (code) => widget.source.logExport(
        'operational',
        from: _span.from,
        to: _span.to,
        simulated: data.isSimulated,
        format: code,
        filters: const {'kind': 'pilot_summary'},
      ),
    );
  }

  List<(String, int)> _separate(DashboardFigures f) => [
    ('Skipped or not served', f.unservedSteps),
    ('Left before finishing', f.count('left')),
    ('Incomplete', f.count('incomplete')),
    ('Referred', f.count('referred')),
    ('Emergency', f.emergencies),
    ('Encoded after outage', f.outage),
    // Bookings have no service steps, so the filters cannot apply to them.
    if (_noShows != null && _service == null && _station == null && _who.isEveryone) ('No-show bookings', _noShows!),
  ];

  @override
  Widget build(BuildContext context) {
    final visits = _visits;
    final services =
        _simulated?.services ?? DashboardFigures(visits ?? const [], const [], _span.from, _span.to).services;
    final isHealthStaff = SessionScope.of(context).snapshot.role == StaffRole.healthWorker;

    return ReportPage(
      title: 'Dashboard',
      subtitle: 'Patient volume and waiting time, from the queue timestamps.',
      actions: [
        TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
        ...exportButtons(enabled: visits != null && _figures.patients != 0, onExport: _export),
        OutlinedButton.icon(
          onPressed: visits == null || _figures.patients == 0 ? null : _exportPilotSummary,
          icon: const Icon(Icons.summarize_outlined),
          label: const Text('Pilot summary (PDF)'),
        ),
        OutlinedButton.icon(
          onPressed: visits == null || _figures.patients == 0 ? null : _exportPack,
          icon: const Icon(Icons.description_outlined),
          label: const Text('Report pack (PDF)'),
        ),
      ],
      filters: [
        PeriodFilter(span: _span, onChanged: _show, years: {for (final m in _months) m.year}.toList()),
        AppDropdown<String>(
          key: ValueKey(('service', _service, services.length)),
          label: 'Service',
          value: _service ?? '',
          items: [('', 'All services'), ...services],
          onChanged: (s) => _filter(() => _service = s == '' ? null : s),
        ),
        AppDropdown<String>(
          key: ValueKey(('station', _station, _stations.length)),
          label: 'Station',
          value: _station ?? '',
          items: [('', 'All stations'), for (final s in _stations) (s.id, s.name)],
          onChanged: (s) => _filter(() => _station = s == '' ? null : s),
        ),
        ...whoFilters(value: _who, onChanged: _changeWho),
        DataFilter(
          choices: _choices,
          value: _data,
          onChanged: (d) {
            if (d == _data) return;
            _data = d;
            _service = null;
            _show(DateSpan.startOf(d));
          },
        ),
      ],
      children: [
        if (_data.isSimulated) const SimulatedNotice(),
        if (isHealthStaff && !_data.isSimulated)
          const ReportNotice(
            icon: Icons.visibility_outlined,
            text: 'These figures cover only the visits at your assigned stations.',
          ),
        if (_failed)
          ReportMessage(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load the report',
            message: 'Check the internet connection, then try again.',
            action: FilledButton(onPressed: _load, child: const Text('Try again')),
          )
        else if (visits == null)
          const ReportLoading()
        else
          ..._content(context, _figures),
      ],
    );
  }

  Widget _weekdayPanel(DashboardFigures f) {
    final days = f.byWeekday;
    final busiest = days
        .where((d) => d.average != null)
        .fold<WeekdayFigure?>(null, (best, d) => best == null || d.average! > best.average! ? d : best);
    return ReportPanel(
      title: 'Busiest days of the week',
      note: busiest == null
          ? _span.label
          : '${_span.label}. ${busiest.name} is the busiest: about ${busiest.average!.round()} patients on a day with patients.',
      child: ColumnChart(
        unit: 'patients',
        points: [
          for (final d in days)
            ColumnPoint(
              d.name.substring(0, 3),
              '${d.name}: ${plural(d.patients, 'patient')}'
              '${d.average == null ? '' : ', about ${d.average!.round()} on a day with patients'}',
              d.patients,
            ),
        ],
      ),
    );
  }

  Widget _targetPanel(DashboardFigures f) {
    final text = Theme.of(context).textTheme;
    final (within, finished) = f.withinTarget(_target);
    return ReportPanel(
      title: 'Time at the RHU against a target',
      note: 'From arrival to finished. The target is for the RHU to choose; the system does not enforce it.',
      trailing: SizedBox(
        width: 190,
        child: AppDropdown<int>(
          key: ValueKey(('target', _target)),
          label: 'Target',
          value: _target,
          items: [
            for (final m in const [30, 60, 90, 120, 180]) (m, '$m minutes'),
          ],
          onChanged: (m) => setState(() => _target = m ?? _target),
        ),
      ),
      child: finished == 0
          ? Text(
              _data.isSimulated
                  ? 'A simulated dataset comes already added up, so this is counted for the pilot records only.'
                  : 'No finished visit with a time in this period yet.',
              style: text.bodyMedium,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${(100 * within / finished).round()}% finished within $_target minutes',
                  style: text.headlineSmall,
                ),
                Text('$within of ${plural(finished, 'finished visit')} with a time.', style: text.bodyLarge),
                const SizedBox(height: 12),
                BarRow(name: 'Within $_target minutes', value: '$within', share: within / finished),
                BarRow(name: 'Longer', value: '${finished - within}', share: (finished - within) / finished),
              ],
            ),
    );
  }

  Widget _qualityPanel(DataQuality q) {
    final rows = _qualityRows(q);
    final problems = rows.fold<int>(0, (n, r) => n + (r[1] as int));
    return ReportPanel(
      title: 'What is missing from the records',
      note:
          'Counts of records, never names. The filters on this page do not apply. '
          '${problems == 0 ? 'Nothing is missing in this period.' : 'Fix these before trusting the figures above.'}',
      child: ReportTable(
        columns: const ['Item', 'Count', 'Out of'],
        rows: [
          for (final r in rows) ['${r[0]}', thousands(r[1] as int), r[2] == null ? '-' : thousands(r[2] as int)],
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, DashboardFigures f) {
    if (f.patients == 0) {
      return [
        ReportMessage(
          icon: Icons.event_busy_outlined,
          title: 'No records for this period',
          message: _who.isEveryone || _data.isSimulated
              ? '${_span.label}. Change the filters, or look further back.'
              : '${_span.label}. There may be no such patients, or too few to show without identifying anyone. Try a longer period or All ages.',
          action: _span.period == Period.quarter || _data.isSimulated
              ? null
              : FilledButton(
                  onPressed: () => _show(DateSpan.of(Period.quarter)),
                  child: const Text('Show the last 90 days'),
                ),
        ),
      ];
    }
    final hours = ReportPanel(
      title: 'When patients arrive',
      note: _span.isOneDay ? 'Arrivals in each hour' : 'Arrivals in each hour, all days together',
      child: ColumnChart(
        unit: 'arrivals',
        points: [
          for (final (h, n) in f.byHour)
            ColumnPoint(
              '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}',
              '${Fmt.time(DateTime(2000, 1, 1, h))} to ${Fmt.time(DateTime(2000, 1, 1, h + 1))}',
              n,
            ),
        ],
      ),
    );
    final most = f.byService.first.$2;
    final services = ReportPanel(
      title: 'Services availed',
      note: 'Patients by the service they came for',
      child: LayoutBuilder(
        builder: (context, box) {
          // A long list is read down, in columns when there is room.
          // Under the full-width table it has room for two columns, so short lists sit side by side too.
          final columns = (box.maxWidth / 360).floor().clamp(1, f.byService.length > 8 ? 3 : 2);
          final rows = (f.byService.length / columns).ceil();
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (name, n) in f.byService.skip(c * rows).take(rows))
                        BarRow(name: name, value: thousands(n), share: n / most),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
    final table = ReportPanel(
      title: 'Figures by station',
      note: 'Wait is from joining the line to being called. Emergencies and outage records are not timed.',
      child: ReportTable(
        columns: const ['Station', 'Served', 'Still waiting', 'Wait', 'Service', 'Not served'],
        rows: [
          for (final s in f.stations)
            [
              s.station.name,
              thousands(s.served),
              '${s.waitingNow}',
              minutesLabel(s.wait),
              minutesLabel(s.service),
              '${s.unserved}',
            ],
        ],
      ),
    );
    return [
      StationJourney(figures: f, period: _span.label),
      const SizedBox(height: 16),
      if (_span.isOneDay)
        ReportRow(hours, services, flex: const (7, 5))
      else ...[
        ReportRow(
          ReportPanel(
            title: 'Patients per ${_shownGrain.label.toLowerCase()}',
            note: _span.label,
            trailing: GrainPicker(
              value: _shownGrain,
              // More days than the chart has room for.
              off: {if (f.byDay.length > 400) Grain.day},
              onChanged: (g) => setState(() => _grain = g),
            ),
            child: ColumnChart(unit: 'patients', points: grainPoints(_shownGrain, f.byDay)),
          ),
          hours,
          flex: const (7, 5),
        ),
      ],
      if (!_span.isOneDay) ...[
        const SizedBox(height: 16),
        ReportRow(_weekdayPanel(f), _targetPanel(f), flex: const (7, 5)),
      ] else ...[
        const SizedBox(height: 16),
        _targetPanel(f),
      ],
      const SizedBox(height: 16),
      // The table gets the full width, so every column shows: beside the services it was cut off at 1440 px.
      table,
      if (!_span.isOneDay) ...[const SizedBox(height: 16), services],
      if (_data.isSimulated && _months.isNotEmpty) ...[
        const SizedBox(height: 24),
        CompareYears(_months, service: _serviceName(f)),
      ],
      if (_quality case final q?) ...[const SizedBox(height: 24), _qualityPanel(q)],
      const SizedBox(height: 24),
      _Separate(_separate(f)),
      const SizedBox(height: 24),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () => context.go(Routes.reportsMap),
            icon: const Icon(Icons.map_outlined),
            label: const Text('See where patients come from'),
          ),
        ],
      ),
    ];
  }
}

/// Counts kept out of the averages. Zeros are muted so the others stand out.
class _Separate extends StatelessWidget {
  const _Separate(this.items);

  final List<(String, int)> items;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text('Reported separately', style: text.titleLarge)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 36,
          runSpacing: 16,
          children: [
            for (final (name, n) in items)
              MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$n',
                      style: text.headlineSmall?.copyWith(color: n == 0 ? scheme.onSurfaceVariant : scheme.onSurface),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(name, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
