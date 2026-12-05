import 'package:material_ui/material_ui.dart';

import '../../data/models/forecast.dart';
import '../../data/models/reports.dart';
import '../../data/repositories/reports_source.dart';
import '../reports/widgets/report_page.dart';
import '../../core/widgets/paragraph.dart';

/// "Mark as reviewed" for the trend on screen (flowchart: staff reviews the analytical output).
/// A review is a short note kept in the database and the audit log. It does not change the forecast, raise an alert
/// or declare anything. Only health staff and admin reach this page.
class TrendReviewPanel extends StatefulWidget {
  const TrendReviewPanel({
    super.key,
    required this.source,
    required this.data,
    required this.category,
    required this.barangay,
    required this.forecast,
  });

  final ReportsSource source;
  final ReportData data;
  final String category;
  final String? barangay;
  final Forecast forecast;

  @override
  State<TrendReviewPanel> createState() => _TrendReviewPanelState();
}

class _TrendReviewPanelState extends State<TrendReviewPanel> {
  List<TrendReview>? _reviews;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TrendReviewPanel old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data || old.category != widget.category || old.barangay != widget.barangay) _load();
  }

  Future<void> _load() async {
    final (data, category, barangay) = (widget.data, widget.category, widget.barangay);
    setState(() {
      _reviews = null;
      _failed = false;
    });
    try {
      final rows = await widget.source.trendReviews(data, category: category, barangay: barangay);
      if (!mounted || data != widget.data || category != widget.category || barangay != widget.barangay) return;
      setState(() => _reviews = rows);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _mark() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(category: widget.category, barangay: widget.barangay),
    );
    if (note == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.source.addTrendReview(
        widget.data,
        category: widget.category,
        barangay: widget.barangay,
        method: widget.forecast.method.label,
        possibleIncrease: widget.forecast.isPossibleIncrease,
        note: note,
      );
      messenger.showSnackBar(const SnackBar(content: Text('Saved. This review is in the audit log.')));
      if (mounted) await _load();
    } on Object {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save the review. Check the connection and that you are signed in as health staff or admin.',
          ),
        ),
      );
    }
  }

  static String _when(DateTime t) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${t.day} ${m[t.month - 1]} ${t.year}, $h:${'${t.minute}'.padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final reviews = _reviews;
    return ReportPanel(
      title: 'Staff review',
      note: '${widget.barangay ?? 'All barangays'}, ${widget.category}. Saved in the audit log.',
      trailing: FilledButton.tonalIcon(
        onPressed: reviews == null && !_failed ? null : _mark,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Mark as reviewed'),
      ),
      child: _failed
          ? Row(
              children: [
                const Expanded(child: Text('Could not load the reviews.')),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ],
            )
          : reviews == null
          ? const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator())
          : reviews.isEmpty
          ? Paragraph('Not reviewed yet.', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final r in reviews.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_when(r.reviewedAt)}  |  ${r.method}, ${r.possibleIncrease ? 'possible increase' : 'no increase flagged'}',
                          style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        Paragraph(r.note, style: text.bodyMedium),
                      ],
                    ),
                  ),
                if (reviews.length > 5)
                  Paragraph('${reviews.length - 5} older reviews are in the audit log.', style: text.bodySmall),
              ],
            ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.category, required this.barangay});

  final String category;
  final String? barangay;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final note = _note.text.trim();
    if (note.length < TrendReview.minNote) {
      setState(
        () => _error =
            'Write at least ${TrendReview.minNote} letters, for example what staff will do or why no action is needed.',
      );
      return;
    }
    Navigator.pop(context, note);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Mark as reviewed'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.barangay ?? 'All barangays'}, ${widget.category}'),
          const SizedBox(height: 4),
          const Text('Simulated data. A possible trend for staff review, not a diagnosis. Do not write patient names.'),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            maxLength: TrendReview.maxNote,
            decoration: InputDecoration(labelText: 'Your note', errorText: _error, border: const OutlineInputBorder()),
            onChanged: (_) => setState(() => _error = null),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _save, child: const Text('Save review')),
    ],
  );
}
