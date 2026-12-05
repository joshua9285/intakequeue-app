import 'package:material_ui/material_ui.dart';

import '../../../data/models/reports.dart';
import '../../../data/repositories/reports_source.dart';
import '../widgets/report_document.dart';
import '../widgets/report_export.dart';
import '../widgets/report_page.dart';

/// Leading diagnosis categories by sex and age group (Objective 1 and 3: what the RHU's patients came for).
/// The categories are the ones health staff chose at consultation. Counts only, never names and never rates;
/// for health staff and admin only, because a diagnosis category is clinical information.
class DiagnosesScreen extends StatefulWidget {
  const DiagnosesScreen({super.key, required this.source});

  final ReportsSource source;

  @override
  State<DiagnosesScreen> createState() => _DiagnosesScreenState();
}

class _DiagnosesScreenState extends State<DiagnosesScreen> {
  DateSpan _span = DateSpan.of(Period.month);
  ReportData _data = ReportData.pilot;
  List<ReportData> _choices = const [ReportData.pilot];
  List<DiagnosisRow>? _rows;
  List<int> _years = const [];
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
      _rows = null;
      _failed = false;
    });
    try {
      final (choices, counts, months) = await (
        widget.source.visitData(),
        widget.source.diagnosisCounts(_span.from, _span.to, _data),
        widget.source.months(_data),
      ).wait;
      if (!mounted || request != _request) return;
      setState(() {
        _choices = choices;
        _rows = diagnosisRows(counts);
        _years = {for (final m in months) m.year}.toList();
      });
    } on Object {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  static const _columns = ['Diagnosis category', 'All', 'Female', 'Male', '0-4', '5-9', '10-19', '20-59', '60+'];

  List<List<String>> get _table => [
    for (final r in _rows!)
      [
        r.category,
        r.total.label,
        r.bySex[PatientSex.female.code]?.label ?? '0',
        r.bySex[PatientSex.male.code]?.label ?? '0',
        for (final a in AgeGroup.values) r.byAge[a.code]?.label ?? '0',
      ],
  ];

  ReportDocument _document() => ReportDocument(
    title: 'IntakeQueue leading diagnosis categories',
    period: _span.label,
    dataName: _data.name,
    simulated: _data.isSimulated,
    notes: const [
      'Counts of consultations by the primary diagnosis category chosen by the health professional. Not rates.',
      'A count below the privacy limit is hidden: "few" stands for a hidden count, and a number with + means at least that many.',
      'Not a diagnosis of any person. Staff review before any use.',
    ],
    tables: [
      ExportTable(heading: 'Consultations by diagnosis category, sex and age group', columns: _columns, rows: _table),
    ],
  );

  Future<void> _export(ExportFormat format) => exportReport(
    context,
    doc: _document(),
    fileName: 'intakequeue-leading-diagnoses-${_span.from.toIso8601String().substring(0, 10)}',
    format: format,
    log: (code) => widget.source.logExport(
      'operational',
      from: _span.from,
      to: _span.to,
      simulated: _data.isSimulated,
      format: code,
      filters: const {'kind': 'leading_diagnoses'},
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return ReportPage(
      title: 'Leading diagnoses',
      subtitle: 'What patients came for, by the category health staff chose. Counts, not rates.',
      actions: [
        TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
        ...exportButtons(enabled: rows != null && rows.isNotEmpty, onExport: _export),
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
            title: 'Could not load the diagnoses',
            message: 'Check the internet connection, then try again.',
            action: FilledButton(onPressed: _load, child: const Text('Try again')),
          )
        else if (rows == null)
          const ReportLoading()
        else if (rows.isEmpty)
          const ReportMessage(
            icon: Icons.inbox_outlined,
            title: 'No diagnosis category in this period',
            message: 'Categories appear once health staff record them at consultation.',
          )
        else
          ReportPanel(
            title: 'Leading diagnosis categories',
            note:
                '${_span.label}. Biggest first. "few" or a number with + means some counts are under the privacy limit and hidden.',
            child: ReportTable(columns: _columns, rows: _table),
          ),
      ],
    );
  }
}
