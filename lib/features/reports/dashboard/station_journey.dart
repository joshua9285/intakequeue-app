import 'package:material_ui/material_ui.dart';

import '../../../data/models/reports.dart';
import '../widgets/charts.dart';
import '../widgets/report_page.dart';
import '../../../core/widgets/paragraph.dart';

/// The answer first: how many patients, how they came, and how long they waited. One row, no boxes.
class StationJourney extends StatelessWidget {
  const StationJourney({super.key, required this.figures, required this.period});

  final DashboardFigures figures;
  final String period;

  @override
  Widget build(BuildContext context) {
    final f = figures;
    final scheme = Theme.of(context).colorScheme;
    final parts = [
      _Figure(f.patients == 1 ? 'Patient' : 'Patients', thousands(f.patients), period),
      _Figure('Booked online', thousands(f.booked), '${thousands(f.walkIns)} ${f.walkIns == 1 ? 'walk-in' : 'walk-ins'}'),
      _Figure('Wait at a station', minutesLabel(f.averageWait), 'Average, until called'),
      _Figure('Whole visit', minutesLabel(f.averageTotal), 'Average, arrival to completed'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final columns = box.maxWidth >= 860 * scale ? 4 : (box.maxWidth >= 480 * scale ? 2 : 1);
            final width = (box.maxWidth - 1) / columns;
            return Container(
              decoration: BoxDecoration(
                border: Border.symmetric(horizontal: BorderSide(color: scheme.outlineVariant)),
              ),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(
                children: [
                  for (final (i, p) in parts.indexed)
                    Container(
                      width: width,
                      padding: EdgeInsets.fromLTRB(i % columns == 0 ? 0 : 24, 12, 16, 12),
                      decoration: BoxDecoration(
                        border: i % columns == 0 ? null : Border(left: BorderSide(color: scheme.outlineVariant)),
                      ),
                      child: p,
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        ReportPanel(
          title: 'Time at each station',
          note: 'Average minutes, in the order patients walk through. Emergencies and outage records are not timed.',
          child: _Times(f.stations),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.note);

  final String label, value, note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: text.displaySmall?.copyWith(height: 1.15, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          Text(label, style: text.titleMedium),
          Paragraph(note, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Every station's wait and service on one scale: hollow is waiting, filled is being served.
class _Times extends StatelessWidget {
  const _Times(this.stations);

  final List<StationFigures> stations;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final longest = stations.fold<double>(0, (m, s) {
      final t = (s.wait ?? 0) + (s.service ?? 0);
      return t > m ? t : m;
    });
    Widget key(bool filled, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 24, height: 14, decoration: _look(scheme, filled)),
        const SizedBox(width: 8),
        Flexible(child: Paragraph(label, style: text.bodyMedium)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (longest == 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Paragraph('No station step has been timed yet in this period.', style: text.bodyLarge),
          )
        else ...[
          Wrap(spacing: 24, runSpacing: 4, children: [key(false, 'Waiting'), key(true, 'Being served')]),
          const SizedBox(height: 8),
        ],
        for (final (i, s) in stations.indexed) ...[
          if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
          _StationTime(s, longest),
        ],
      ],
    );
  }
}

BoxDecoration _look(ColorScheme scheme, bool filled) => BoxDecoration(
  color: filled ? scheme.primary : null,
  borderRadius: BorderRadius.circular(4),
  border: Border.all(color: filled ? scheme.primary : scheme.outline, width: 2),
);

class _StationTime extends StatelessWidget {
  const _StationTime(this.s, this.longest);

  final StationFigures s;
  final double longest;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final name = Row(
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: scheme.secondary, width: 2),
          ),
          child: Text(
            s.station.id.replaceAll(RegExp(r'\D'), ''),
            textScaler: TextScaler.noScaling,
            style: text.titleSmall?.copyWith(height: 1, color: scheme.secondary),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(s.station.name, style: text.titleMedium?.copyWith(height: 1.25))),
      ],
    );
    final words = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: minutesLabel(s.wait),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const TextSpan(text: ' wait, '),
          TextSpan(
            text: minutesLabel(s.service),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const TextSpan(text: ' service'),
          if (s.waitingNow > 0)
            TextSpan(
              text: '\n${s.waitingNow} still waiting',
              style: TextStyle(color: scheme.secondary, fontWeight: FontWeight.w700),
            ),
        ],
      ),
      style: text.bodyMedium?.copyWith(height: 1.35, fontFeatures: const [FontFeature.tabularFigures()]),
    );
    final bar = longest == 0
        ? const SizedBox.shrink()
        : ExcludeSemantics(
            child: GrowIn(
              builder: (context, t) => LayoutBuilder(
                builder: (context, box) {
                  double px(double? m) => (m ?? 0) / longest * (box.maxWidth - 2);
                  Widget part(double? m, bool filled, String tip) => (m ?? 0) <= 0
                      ? const SizedBox.shrink()
                      : Tooltip(
                          message: '${s.station.name}: $tip ${minutesLabel(m)}',
                          child: Container(
                            width: px(m).clamp(4.0, box.maxWidth / 1.05),
                            height: 26,
                            decoration: _look(scheme, filled),
                          ),
                        );
                  return Transform.scale(
                    scaleX: t.clamp(.02, 1),
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      height: 26,
                      child: ClipRect(
                        child: OverflowBox(
                          maxWidth: double.infinity,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              part(s.wait, false, 'waiting'),
                              const SizedBox(width: 2),
                              part(s.service, true, 'being served'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            return box.maxWidth >= 760 * scale
                ? Row(
                    children: [
                      SizedBox(width: 250 * scale, child: name),
                      const SizedBox(width: 20),
                      Expanded(child: bar),
                      const SizedBox(width: 24),
                      SizedBox(width: 240 * scale, child: words),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      name,
                      const SizedBox(height: 10),
                      bar,
                      const SizedBox(height: 8),
                      words,
                    ],
                  );
          },
        ),
      ),
    );
  }
}
