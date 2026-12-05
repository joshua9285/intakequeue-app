import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/luisiana_shapes.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../data/models/reports.dart';
import '../../../data/repositories/reports_source.dart';
import '../widgets/charts.dart';
import '../widgets/report_document.dart';
import '../widgets/report_export.dart';
import '../widgets/report_page.dart';
import '../widgets/who_filter.dart';
import 'heat_map.dart';
import '../../../core/widgets/paragraph.dart';

/// Barangay health service map (Fig. 18, Objective 2). Descriptive only: where patients come from and
/// which service they availed. Counts, not rates; no prediction here.
class BarangayMapScreen extends StatefulWidget {
  const BarangayMapScreen({super.key, required this.source});

  final ReportsSource source;

  @override
  State<BarangayMapScreen> createState() => _BarangayMapScreenState();
}

class _BarangayMapScreenState extends State<BarangayMapScreen> {
  DateSpan _span = DateSpan.of(Period.month);
  ReportData _data = ReportData.pilot;
  List<ReportData> _choices = const [ReportData.pilot];
  List<BarangayCount>? _counts;
  List<int> _years = const [];
  String? _selected;

  /// The services shown. Empty means all of them.
  Set<String> _picked = {};
  ReportWho _who = ReportWho.everyone;
  bool _table = false, _showAll = false, _failed = false;
  int _request = 0;
  final _hovered = ValueNotifier<String?>(null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hovered.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _counts = null;
      _failed = false;
    });
    try {
      final (choices, counts, months) = await (
        widget.source.visitData(),
        widget.source.barangayCounts(_span.from, _span.to, _data, who: _who),
        widget.source.months(_data),
      ).wait;
      if (!mounted || request != _request) return;
      setState(() {
        _choices = choices;
        _counts = counts;
        _years = {for (final m in months) m.year}.toList();
        _picked = {for (final s in _picked) if (counts.any((c) => c.service == s)) s};
      });
    } on Object {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  List<BarangayCount> get _kept => [
    for (final c in _counts!)
      if (_picked.isEmpty || _picked.contains(c.service)) c,
  ];

  List<String> get _services => {for (final c in _counts ?? const <BarangayCount>[]) c.service}.toList()..sort();

  /// Every place of the table: the 23 barangays, then those that are not on the map.
  static final _places = [for (final b in luisianaBarangays) b.name, outsideLuisiana, unknownBarangay];

  (List<String>, List<List<String>>) get _rows {
    final services = [for (final s in _services) if (_picked.isEmpty || _picked.contains(s)) s];
    final totals = BarangayTotal.of(_kept);
    return (
      ['Barangay', ...services, if (services.length > 1) 'All'],
      [
        for (final place in _selected == null ? _places : [_selected!])
          [
            place,
            for (final s in services) _cell(_kept.where((c) => c.barangay == place && c.service == s)),
            if (services.length > 1) (totals[place] ?? const BarangayTotal()).label,
          ],
      ],
    );
  }

  /// "All services", the name of one, or "3 of 11 services".
  String get _servicesLabel => _picked.isEmpty
      ? 'All services'
      : _picked.length == 1
      ? _picked.first
      : '${_picked.length} of ${_services.length} services';

  Future<void> _pickServices() async {
    final chosen = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _ServicePicker(all: _services, picked: _picked),
    );
    if (chosen != null) setState(() => _picked = chosen);
  }

  static String _cell(Iterable<BarangayCount> counts) =>
      counts.isEmpty ? '0' : BarangayTotal.of(counts).values.first.label;

  /// What the CSV and the PDF both say, so the two files always agree.
  ReportDocument _document() {
    final (columns, rows) = _rows;
    return ReportDocument(
      title: 'IntakeQueue barangay health service map',
      period: _span.label,
      dataName: _data.name,
      simulated: _data.isSimulated,
      notes: [
        'Counts of patients per service availed. Not rates.',
        if (!_who.isEveryone) 'Only patients counted by the Sex and Age group filters: ${_who.label}.',
        'A count below the privacy limit is hidden: "few" stands for a hidden count, and a number with + means at least that many.',
      ],
      facts: [
        ('Barangay', _selected ?? 'All barangays'),
        ('Services', _picked.isEmpty ? 'All services' : (_services.where(_picked.contains).join('; '))),
        ('Sex', _who.sex?.label ?? 'All'),
        ('Age group', _who.ageGroup?.label ?? 'All ages'),
      ],
      tables: [ExportTable(heading: 'Patients by barangay and service availed', columns: columns, rows: rows)],
    );
  }

  Future<void> _export(ExportFormat format) => exportReport(
    context,
    doc: _document(),
    fileName: 'intakequeue-barangay-map-${_span.from.toIso8601String().substring(0, 10)}',
    format: format,
    log: (code) => widget.source.logExport(
      'barangay_map',
      from: _span.from,
      to: _span.to,
      simulated: _data.isSimulated,
      format: code,
      filters: _who.isEveryone ? const {} : _who.logged,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final counts = _counts;
    return ReportPage(
      title: 'Barangay health service map',
      subtitle: 'Where patients come from and the service they availed. Counts, not rates.',
      actions: [
        TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
        ...exportButtons(enabled: counts != null && counts.isNotEmpty, onExport: _export),
      ],
      filters: [
        PeriodFilter(
          span: _span,
          years: _years,
          onChanged: (s) {
            _span = s;
            _load();
          },
        ),
        AppDropdown<String>(
          key: ValueKey(('barangay', _selected)),
          label: 'Barangay',
          value: _selected ?? '',
          items: [
            ('', 'All barangays'),
            for (final b in luisianaBarangays) (b.name, b.name),
            (outsideLuisiana, outsideLuisiana),
            (unknownBarangay, unknownBarangay),
          ],
          onChanged: (b) => setState(() => _selected = b == '' ? null : b),
        ),
        OutlinedButton.icon(
          onPressed: counts == null ? null : _pickServices,
          icon: const Icon(Icons.checklist),
          label: Text('Services: $_servicesLabel', overflow: TextOverflow.ellipsis),
        ),
        ...whoFilters(
          value: _who,
          onChanged: (w) {
            if (w == _who) return;
            _who = w;
            _load();
          },
        ),
        DataFilter(
          choices: _choices,
          value: _data,
          onChanged: (d) {
            if (d == _data) return;
            _data = d;
            _span = DateSpan.startOf(d);
            _load();
          },
        ),
      ],
      children: [
        if (_data.isSimulated) const SimulatedNotice(),
        if (_failed)
          ReportMessage(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load the map',
            message: 'Check the internet connection, then try again.',
            action: FilledButton(onPressed: _load, child: const Text('Try again')),
          )
        else if (counts == null)
          const ReportLoading()
        else
          ..._content(context),
      ],
    );
  }

  List<Widget> _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final totals = BarangayTotal.of(_kept);
    final onMap = [for (final b in luisianaBarangays) totals[b.name]?.patients ?? 0];
    final most = onMap.reduce(math.max);
    final scale = HeatScale(most, Theme.of(context).brightness == Brightness.dark);
    final total = totals.values.fold<int>(0, (n, t) => n + t.patients);
    final reached = luisianaBarangays.where((b) => !(totals[b.name]?.isEmpty ?? true)).length;

    final toggle = SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('Map'), icon: Icon(Icons.map_outlined)),
        ButtonSegment(value: true, label: Text('Table'), icon: Icon(Icons.table_rows_outlined)),
      ],
      selected: {_table},
      showSelectedIcon: false,
      onSelectionChanged: (s) => setState(() => _table = s.first),
    );
    final title = totals.isEmpty
        ? 'No records for this period'
        : total == 0
        ? 'Patients from $reached of 23 barangays, too few to count'
        : '${thousands(total)} ${total == 1 ? 'patient' : 'patients'} from $reached of 23 barangays';
    final note =
        '${_selected ?? 'All barangays'}, $_servicesLabel, ${_span.label}. '
        '${_who.isEveryone ? '' : '${_who.label}. '}'
        '${_picked.length != 1 ? 'A patient who availed two services is counted once in each. ' : ''}'
        '${totals.values.any((t) => t.hidden) ? 'Small counts are hidden: "few", or a + after the number.' : ''}';

    if (_table) {
      final (columns, rows) = _rows;
      return [
        ReportPanel(
          title: title,
          note: note,
          trailing: toggle,
          child: ReportTable(columns: columns, rows: rows),
        ),
      ];
    }
    return [
      ReportRow(
        ReportPanel(
          title: title,
          note: note,
          trailing: toggle,
          child: LayoutBuilder(
            builder: (context, box) {
              final map = HeatMap(
                totals: totals,
                scale: scale,
                selected: _selected,
                hovered: _hovered,
                onSelect: (b) => setState(() => _selected = b),
              );
              // The empty corner of the map holds the legend when there is room.
              return box.maxWidth >= 760
                  ? Stack(
                      children: [
                        map,
                        Positioned(
                          left: 0,
                          bottom: 0,
                          width: box.maxWidth * 0.46,
                          child: HeatLegend(scale: scale),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        map,
                        const SizedBox(height: 12),
                        HeatLegend(scale: scale),
                      ],
                    );
            },
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A chosen barangay's services take the list's place, so nothing below moves. The close button,
            // or the same barangay on the map, brings the list back.
            if (_selected != null)
              _details(_selected!)
            else
              ReportPanel(
                title: 'By barangay',
                note: 'Choose one to see its services',
                child: _ranking(totals, scale, most),
              ),
            const SizedBox(height: 16),
            ReportPanel(
              title: 'Not on the map',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final place in const [outsideLuisiana, unknownBarangay])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      child: Row(
                        children: [
                          Expanded(child: Paragraph(place, style: text.bodyMedium)),
                          Text(
                            (totals[place] ?? const BarangayTotal()).label,
                            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        flex: const (9, 4),
        breakAt: 1000,
      ),
    ];
  }

  Widget _ranking(Map<String, BarangayTotal> totals, HeatScale scale, int most) {
    final names = [for (final b in luisianaBarangays) b.name]
      ..sort((a, b) {
        final byCount = (totals[b]?.patients ?? 0).compareTo(totals[a]?.patients ?? 0);
        return byCount != 0 ? byCount : luisianaOrder(a).compareTo(luisianaOrder(b));
      });
    final shown = _showAll ? names : names.take(8);
    return ValueListenableBuilder(
      valueListenable: _hovered,
      builder: (context, hovered, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final name in shown)
            BarRow(
              key: ValueKey(name),
              name: name,
              value: (totals[name] ?? const BarangayTotal()).label,
              share: most == 0 ? 0 : (totals[name]?.patients ?? 0) / most,
              selected: name == _selected || name == hovered,
              onHover: (on) => _hovered.value = on ? name : null,
              onTap: () => setState(() => _selected = _selected == name ? null : name),
            ),
          TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(_showAll ? 'Show the top 8' : 'Show all 23 barangays'),
          ),
        ],
      ),
    );
  }

  static int luisianaOrder(String name) => luisianaBarangays.indexWhere((b) => b.name == name);

  /// The services availed by the patients of one barangay, whatever the service filter is.
  Widget _details(String barangay) {
    final rows = [
      for (final c in _counts!)
        if (c.barangay == barangay) c,
    ]..sort((a, b) => (b.patients ?? 0).compareTo(a.patients ?? 0));
    final most = rows.fold<int>(0, (m, c) => math.max(m, c.patients ?? 0));
    return ReportPanel(
      title: barangay,
      note: 'Patients by service availed',
      trailing: TextButton.icon(
        onPressed: () => setState(() => _selected = null),
        icon: const Icon(Icons.arrow_back),
        label: const Text('All barangays'),
      ),
      child: rows.isEmpty
          ? const Text('No records in this period.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in rows)
                  BarRow(
                    name: c.service,
                    value: c.patients == null ? 'few' : '${c.patients}',
                    share: most == 0 ? 0 : (c.patients ?? 0) / most,
                    selected: _picked.contains(c.service),
                  ),
              ],
            ),
    );
  }
}

/// Choose which services the map and the table count. Nothing chosen means all.
class _ServicePicker extends StatefulWidget {
  const _ServicePicker({required this.all, required this.picked});

  final List<String> all;
  final Set<String> picked;

  @override
  State<_ServicePicker> createState() => _ServicePickerState();
}

class _ServicePickerState extends State<_ServicePicker> {
  late final Set<String> _chosen = {...widget.picked};

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Services to show'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in widget.all)
              CheckboxListTile(
                value: _chosen.contains(s),
                title: Text(s),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (on) => setState(() => on == true ? _chosen.add(s) : _chosen.remove(s)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => setState(_chosen.clear), child: const Text('Show all services')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(context, {..._chosen}), child: const Text('Apply')),
    ],
  );
}
