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
import '../widgets/save_csv.dart';
import 'station_journey.dart';

/// Dashboard (Fig. 18): patient volume and waiting time, by day, service and station.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.source});

  final ReportsSource source;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DateSpan _span = DateSpan.of(Period.today);
  ReportData _data = ReportData.pilot;
  List<ReportData> _choices = const [ReportData.pilot];
  List<StationInfo> _stations = const [];
  List<VisitRecord>? _visits;
  int? _noShows;
  String? _service, _station;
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
      _failed = false;
    });
    try {
      final (choices, stations, visits, noShows) = await (
        widget.source.visitData(),
        widget.source.stations(),
        widget.source.visits(_span.from, _span.to, _data),
        widget.source.noShows(_span.from, _span.to, _data),
      ).wait;
      if (!mounted || request != _request) return;
      setState(() {
        _choices = choices;
        _stations = stations;
        _visits = visits;
        _noShows = noShows;
        if (!visits.any((v) => v.serviceId == _service)) _service = null;
      });
    } on Object {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  void _show(DateSpan span) {
    _span = span;
    _load();
  }

  DashboardFigures get _figures {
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

  Future<void> _export() async {
    final f = _figures;
    final saved = saveCsv('intakequeue-dashboard-${_span.from.toIso8601String().substring(0, 10)}.csv', [
      ['IntakeQueue dashboard', _span.label],
      ['Data', _data.isSimulated ? 'SIMULATED: ${_data.name}' : _data.name],
      ['Service', _service == null ? 'All services' : f.visits.firstOrNull?.serviceName],
      ['Patients', f.patients],
      ['Booked', f.booked],
      ['Walk-in', f.walkIns],
      ['Average queue wait (min)', f.averageWait?.toStringAsFixed(1)],
      ['Average total time (min)', f.averageTotal?.toStringAsFixed(1)],
      [],
      ['Station', 'Served', 'Average wait (min)', 'Average service (min)', 'Skipped or not served'],
      for (final s in f.stations)
        [s.station.name, s.served, s.wait?.toStringAsFixed(1), s.service?.toStringAsFixed(1), s.unserved],
      [],
      ['Date', 'Patients'],
      for (final (d, n) in f.byDay) [Fmt.date(d), n],
      [],
      ['Service', 'Patients'],
      for (final (s, n) in f.byService) [s, n],
      [],
      ['Reported separately', 'Count'],
      for (final (name, n) in _separate(f)) [name, n],
    ]);
    if (!saved) return;
    try {
      await widget.source.logExport('operational', from: _span.from, to: _span.to, simulated: _data.isSimulated);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Downloaded, but the export was not logged.')));
      }
    }
  }

  List<(String, int)> _separate(DashboardFigures f) => [
    ('Skipped or not served', f.unservedSteps),
    ('Left before finishing', f.count('left')),
    ('Incomplete', f.count('incomplete')),
    ('Referred', f.count('referred')),
    ('Emergency', f.emergencies),
    ('Encoded after outage', f.outage),
    // Bookings have no service steps, so the filters cannot apply to them.
    if (_noShows != null && _service == null && _station == null) ('No-show bookings', _noShows!),
  ];

  @override
  Widget build(BuildContext context) {
    final visits = _visits;
    final services = {for (final v in visits ?? const <VisitRecord>[]) v.serviceId: v.serviceName}.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final isHealthStaff = SessionScope.of(context).snapshot.role == StaffRole.healthWorker;

    return ReportPage(
      title: 'Dashboard',
      subtitle: 'Patient volume and waiting time, from the queue timestamps.',
      actions: [
        IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _load),
        OutlinedButton.icon(
          onPressed: visits == null || visits.isEmpty ? null : _export,
          icon: const Icon(Icons.download_outlined),
          label: const Text('Export CSV'),
        ),
      ],
      filters: [
        PeriodFilter(span: _span, onChanged: _show),
        AppDropdown<String>(
          key: ValueKey(('service', _service, services.length)),
          label: 'Service',
          value: _service ?? '',
          items: [('', 'All services'), for (final s in services) (s.key, s.value)],
          onChanged: (s) => setState(() => _service = s == '' ? null : s),
        ),
        AppDropdown<String>(
          key: ValueKey(('station', _station, _stations.length)),
          label: 'Station',
          value: _station ?? '',
          items: [('', 'All stations'), for (final s in _stations) (s.id, s.name)],
          onChanged: (s) => setState(() => _station = s == '' ? null : s),
        ),
        DataFilter(
          choices: _choices,
          value: _data,
          onChanged: (d) {
            _data = d;
            _load();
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

  List<Widget> _content(BuildContext context, DashboardFigures f) {
    if (f.patients == 0) {
      return [
        ReportMessage(
          icon: Icons.event_busy_outlined,
          title: 'No records for this period',
          message: '${_span.label}. Change the filters, or look further back.',
          action: _span.period == Period.quarter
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final (name, n) in f.byService) BarRow(name: name, value: '$n', share: n / most)],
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
              '${s.served}',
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
            title: 'Patients per day',
            note: _span.label,
            child: ColumnChart(
              unit: 'patients',
              points: [
                for (final (d, n) in f.byDay) ColumnPoint(Fmt.date(d).replaceAll(' ${d.year}', ''), Fmt.date(d), n),
              ],
            ),
          ),
          hours,
          flex: const (7, 5),
        ),
      ],
      const SizedBox(height: 16),
      if (_span.isOneDay) table else ReportRow(table, services, flex: const (7, 5)),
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
        Semantics(header: true, child: Text('Reported separately', style: text.headlineSmall?.copyWith(fontSize: 21))),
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
