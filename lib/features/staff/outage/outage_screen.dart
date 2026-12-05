import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard, StatusPill;
import '../../../data/models/desk.dart';
import '../../../data/models/patient_portal.dart' show BookingCatalog, rhuToday;
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../widgets/paper_columns.dart';
import '../widgets/patient_finder.dart';
import '../widgets/patient_form.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import '../../../core/widgets/paragraph.dart';

/// Outage log (Fig. 21): when the server cannot be reached, the desk writes each patient on paper
/// (the 5 columns in the band). When it is back, the desk records the outage and types every
/// paper line in, so the day's reports and the barangay map stay complete.
class OutageScreen extends StatefulWidget {
  const OutageScreen({super.key, required this.source});

  final DeskSource source;

  @override
  State<OutageScreen> createState() => _OutageScreenState();
}

/// "9:05", "09:05", "9:05 am" or "1:30 PM" on [day]; null when it is not a time.
DateTime? parseClock(String text, DateTime day) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([ap]\.?m\.?)?$', caseSensitive: false).firstMatch(text.trim());
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2]!);
  final half = m[3]?.toLowerCase();
  if (half != null) {
    if (h < 1 || h > 12) return null;
    if (half.startsWith('p') && h != 12) h += 12;
    if (half.startsWith('a') && h == 12) h = 0;
  }
  if (h > 23 || min > 59) return null;
  return DateTime(day.year, day.month, day.day, h, min);
}

class _OutageScreenState extends State<OutageScreen> {
  // Record an outage
  final _outageForm = GlobalKey<FormState>();
  final _date = TextEditingController(text: BookingCatalog.dateKey(rhuToday()));
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _reason = TextEditingController();

  // Type in a line
  final _lineForm = GlobalKey<FormState>();
  final _paperNo = TextEditingController();
  final _timeIn = TextEditingController();
  final _timeDone = TextEditingController();

  List<Outage>? _outages;
  List<DeskService> _services = const [];
  Outage? _chosen;
  List<EncodedVisit> _lines = const [];
  DeskPatient? _patient;
  bool _newPatient = false;
  String? _serviceId;
  bool _busy = false;
  String? _outageError;
  String? _lineError;

  /// Remounts the finder after a saved line, so it starts empty.
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_date, _start, _end, _reason, _paperNo, _timeIn, _timeDone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final outages = await widget.source.outages();
      final services = await widget.source.services();
      if (mounted) {
        setState(() {
          _outages = outages;
          _services = services;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _outageError = QueueActionException.unexpected(e).message);
    }
  }

  DateTime? get _day => Validators.parseDate(_date.text);

  Future<void> _saveOutage() async {
    if (_busy || !_outageForm.currentState!.validate()) return;
    final day = _day!;
    setState(() {
      _busy = true;
      _outageError = null;
    });
    try {
      final outage = await widget.source.recordOutage(
        startedAt: parseClock(_start.text, day)!,
        endedAt: parseClock(_end.text, day)!,
        reason: _reason.text,
      );
      if (!mounted) return;
      _start.clear();
      _end.clear();
      _reason.clear();
      await _load();
      await _choose(outage);
    } on Object catch (e) {
      if (mounted) setState(() => _outageError = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(Outage outage) async {
    setState(() {
      _chosen = outage;
      _lines = const [];
      _lineError = null;
    });
    try {
      final lines = await widget.source.encodedVisits(outage.id);
      if (mounted && _chosen?.id == outage.id) setState(() => _lines = lines);
    } on Object catch (e) {
      if (mounted) setState(() => _lineError = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _saveLine() async {
    final outage = _chosen, patient = _patient, service = _serviceId;
    if (_busy || outage == null || patient == null || service == null) return;
    if (!_lineForm.currentState!.validate()) return;
    final day = outage.startedAt;
    setState(() {
      _busy = true;
      _lineError = null;
    });
    try {
      await widget.source.encode(
        patientId: patient.id,
        serviceId: service,
        outageId: outage.id,
        visitDate: DateTime(day.year, day.month, day.day),
        paperNo: _paperNo.text,
        arrivedAt: parseClock(_timeIn.text, day)!,
        completedAt: _timeDone.text.trim().isEmpty ? null : parseClock(_timeDone.text, day),
      );
      if (!mounted) return;
      setState(() {
        _patient = null;
        _round++;
        _paperNo.clear();
        _timeIn.clear();
        _timeDone.clear();
      });
      await _choose(outage);
    } on Object catch (e) {
      if (mounted) setState(() => _lineError = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------------ validators

  String? _checkDate(String? v) {
    final d = Validators.parseDate(v);
    if (d == null) return 'Type the date like 2026-12-03';
    if (d.isAfter(rhuToday())) return 'The date is in the future';
    return null;
  }

  String? _checkStart(String? v) =>
      _day == null || parseClock(v ?? '', _day!) != null ? null : 'Type the time like 09:00';

  String? _checkEnd(String? v) {
    final day = _day;
    if (day == null) return null;
    final end = parseClock(v ?? '', day);
    if (end == null) return 'Type the time like 10:30';
    final start = parseClock(_start.text, day);
    if (start != null && !end.isAfter(start)) return 'The end must be after the start';
    return null;
  }

  String? _checkTimeIn(String? v) {
    final day = _chosen?.startedAt;
    if (day == null) return null;
    return parseClock(v ?? '', day) == null ? 'Type the time like 09:05' : null;
  }

  String? _checkTimeDone(String? v) {
    final day = _chosen?.startedAt;
    if (day == null || (v ?? '').trim().isEmpty) return null;
    final done = parseClock(v!, day);
    if (done == null) return 'Type the time like 09:40, or leave it empty';
    final timeIn = parseClock(_timeIn.text, day);
    if (timeIn != null && !done.isAfter(timeIn)) return 'Time done must be after time in';
    return null;
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final chosen = _chosen;
    return StaffPage(
      title: 'Outage log',
      intro: 'When the internet is down, write patients on paper. When it is back, type them in here.',
      bandChildren: const [PaperColumns()],
      children: [
        Paragraph(
          'Only time in and time done are saved. A line without time done is saved as Incomplete.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 16),
        // Left: the outages. Right: the paper lines of the one chosen.
        StaffColumns(
          main: [_recordCard(context), _outagesCard(context)],
          side: [if (chosen != null) _typeInCard(context, chosen)],
          waiting: const StaffWaiting(
            icon: Icons.edit_note_outlined,
            title: 'Type in the paper log',
            message: 'Record the outage, or choose one under Outages. Then type in the patients written on paper.',
          ),
        ),
      ],
    );
  }

  Widget _row(List<Widget> fields) => LayoutBuilder(
    builder: (context, size) => size.maxWidth >= 640
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: f)],
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(height: 12), f],
            ],
          ),
  );

  Widget _recordCard(BuildContext context) => SectionCard(
    title: 'Record an outage',
    children: [
      Form(
        key: _outageForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row([
              TextFormField(
                controller: _date,
                decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)'),
                validator: _checkDate,
              ),
              TextFormField(
                controller: _start,
                decoration: const InputDecoration(labelText: 'Started (HH:MM)', hintText: '09:00'),
                validator: _checkStart,
              ),
              TextFormField(
                controller: _end,
                decoration: const InputDecoration(labelText: 'Ended (HH:MM)', hintText: '10:30'),
                validator: _checkEnd,
              ),
            ]),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Reason (optional)', hintText: 'For example: internet down'),
            ),
          ],
        ),
      ),
      if (_outageError != null) ...[const SizedBox(height: 12), AppNotice(_outageError!)],
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(onPressed: _busy ? null : _saveOutage, child: const Text('Save outage')),
      ),
    ],
  );

  static String _span(Outage o) =>
      '${Fmt.date(o.startedAt)} · ${Fmt.time(o.startedAt)}${o.endedAt == null ? '' : ' to ${Fmt.time(o.endedAt!)}'}';

  Widget _outagesCard(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final outages = _outages;
    return SectionCard(
      title: 'Outages',
      children: [
        if (outages == null)
          const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator())
        else if (outages.isEmpty)
          Paragraph('No outage recorded yet.', style: text.bodyLarge)
        else
          for (final o in outages)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: _chosen?.id == o.id ? scheme.secondaryContainer : null,
              child: ListTile(
                title: Text(_span(o), style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                subtitle: o.reason == null ? null : Text(o.reason!),
                trailing: Icon(_chosen?.id == o.id ? Icons.check_circle : Icons.chevron_right),
                onTap: _busy ? null : () => _choose(o),
              ),
            ),
      ],
    );
  }

  Widget _typeInCard(BuildContext context, Outage outage) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final patient = _patient;
    return SectionCard(
      title: 'Type in the paper log',
      children: [
        Paragraph(_span(outage), style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        if (patient != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${patient.lastName}, ${patient.firstName} · ${patient.patientNo}',
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(onPressed: () => setState(() => _patient = null), child: const Text('Change')),
            ],
          )
        else if (_newPatient) ...[
          PatientForm(
            source: widget.source,
            channel: 'outage_encoding',
            onSaved: (p) => setState(() {
              _patient = p;
              _newPatient = false;
            }),
            onUseExisting: (p) => setState(() {
              _patient = p;
              _newPatient = false;
            }),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _newPatient = false),
              child: const Text('Back to search'),
            ),
          ),
        ] else
          PatientFinder(
            key: ValueKey('outage-finder-$_round'),
            source: widget.source,
            onPick: (p) => setState(() => _patient = p),
            onNew: () => setState(() => _newPatient = true),
          ),
        if (patient != null) ...[
          const SizedBox(height: 16),
          Form(
            key: _lineForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDropdown<String>(
                  label: 'Service',
                  value: _serviceId,
                  items: [for (final s in _services) (s.serviceId, s.name)],
                  onChanged: (v) => setState(() => _serviceId = v),
                ),
                const SizedBox(height: 12),
                _row([
                  TextFormField(
                    controller: _paperNo,
                    decoration: const InputDecoration(labelText: 'Paper no.', hintText: 'P-001'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Type the number written on the paper' : null,
                  ),
                  TextFormField(
                    controller: _timeIn,
                    decoration: const InputDecoration(labelText: 'Time in (HH:MM)', hintText: '09:05'),
                    validator: _checkTimeIn,
                  ),
                  TextFormField(
                    controller: _timeDone,
                    decoration: const InputDecoration(labelText: 'Time done (HH:MM, optional)', hintText: '09:40'),
                    validator: _checkTimeDone,
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _busy || _serviceId == null ? null : _saveLine,
              child: const Text('Save line'),
            ),
          ),
        ],
        if (_lineError != null) ...[const SizedBox(height: 12), AppNotice(_lineError!)],
        const Divider(height: 36),
        Text(
          _lines.isEmpty ? 'No line typed in yet.' : 'Typed in (${_lines.length})',
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final l in _lines) _LineRow(line: l),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});

  final EncodedVisit line;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final done = line.status == 'completed';
    return Container(
      key: const ValueKey('line'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 260),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: Text(line.paperNo, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(line.patientName, style: text.titleMedium),
                      Paragraph(
                        [
                          line.serviceName,
                          'in ${Fmt.time(line.arrivedAt)}',
                          if (line.completedAt != null) 'done ${Fmt.time(line.completedAt!)}',
                        ].join(' · '),
                        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          StatusPill(done ? 'Completed' : 'Incomplete', done ? c.completed : c.skipped),
        ],
      ),
    );
  }
}
