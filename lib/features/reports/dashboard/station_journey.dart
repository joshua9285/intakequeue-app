import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../data/models/reports.dart';
import '../widgets/charts.dart';
import '../widgets/report_page.dart';

/// The patient's way through the stations, drawn to scale: hollow is waiting, filled is being served.
/// Uses the numbered stations of the landing page and the colour of the staff door.
class StationJourney extends StatelessWidget {
  const StationJourney({super.key, required this.figures, required this.period});

  final DashboardFigures figures;
  final String period;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final f = figures;
    Text soft(String s) => Text(s, style: text.bodyMedium?.copyWith(color: Palette.line));

    final volume = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        soft(period),
        const SizedBox(height: 4),
        MergeSemantics(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            children: [
              Text(
                thousands(f.patients),
                style: text.displayLarge?.copyWith(color: Colors.white, fontSize: 76, height: 1.05),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  f.patients == 1 ? 'patient' : 'patients',
                  style: text.titleLarge?.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        soft('${thousands(f.booked)} booked, ${thousands(f.walkIns)} ${f.walkIns == 1 ? 'walk-in' : 'walk-ins'}'),
      ],
    );

    final times = Wrap(
      spacing: 40,
      runSpacing: 12,
      children: [
        _Time('Wait at a station', minutesLabel(f.averageWait)),
        _Time('Whole visit, arrival to completed', minutesLabel(f.averageTotal)),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
      decoration: BoxDecoration(
        color: Palette.ink,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2B4C57)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final right = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              times,
              const SizedBox(height: 22),
              _Strip(f.stations),
              const SizedBox(height: 18),
              _Stations(f.stations),
            ],
          );
          return wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 260, child: volume),
                    const SizedBox(width: 32),
                    Expanded(child: right),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [volume, const SizedBox(height: 24), right],
                );
        },
      ),
    );
  }
}

class _Time extends StatelessWidget {
  const _Time(this.label, this.value);

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodyMedium?.copyWith(color: Palette.line)),
          Text(value, style: text.headlineMedium?.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}

/// Every station's average wait and service minutes, side by side to scale.
class _Strip extends StatelessWidget {
  const _Strip(this.stations);

  final List<StationFigures> stations;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final total = stations.fold<double>(0, (t, s) => t + (s.wait ?? 0) + (s.service ?? 0));
    if (total == 0) {
      return Text(
        'No station step has been timed yet in this period.',
        style: text.bodyMedium?.copyWith(color: Palette.line),
      );
    }
    Widget key(bool filled, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 22, height: 14, decoration: _box(filled)),
        const SizedBox(width: 8),
        Flexible(child: Text(label, style: text.bodySmall?.copyWith(color: Palette.line))),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 20, runSpacing: 4, children: [key(false, 'Waiting'), key(true, 'Being served')]),
        const SizedBox(height: 10),
        Semantics(
          image: true,
          label: [
            for (final s in stations)
              '${s.station.name}: wait ${minutesLabel(s.wait)}, service ${minutesLabel(s.service)}',
          ].join('. '),
          child: GrowIn(
            builder: (context, t) => Transform.scale(
              alignment: Alignment.centerLeft,
              scaleX: t.clamp(0.02, 1),
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    for (final (i, s) in stations.indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      _part('${s.station.name}: waiting ${minutesLabel(s.wait)}', s.wait, total, false),
                      if ((s.wait ?? 0) > 0 && (s.service ?? 0) > 0) const SizedBox(width: 2),
                      _part('${s.station.name}: being served ${minutesLabel(s.service)}', s.service, total, true),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _part(String tip, double? minutes, double total, bool filled) => (minutes ?? 0) <= 0
      ? const SizedBox()
      : Expanded(
          flex: (minutes! / total * 10000).round().clamp(60, 10000),
          child: Tooltip(
            message: tip,
            excludeFromSemantics: true,
            child: Container(decoration: _box(filled)),
          ),
        );

  static BoxDecoration _box(bool filled) => BoxDecoration(
    color: filled ? Palette.sky : null,
    borderRadius: BorderRadius.circular(4),
    border: Border.all(color: filled ? Palette.sky : Palette.mist, width: 2),
  );
}

/// What each part of the strip is, under its step number.
class _Stations extends StatelessWidget {
  const _Stations(this.stations);

  final List<StationFigures> stations;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 640 ? stations.length : (box.maxWidth >= 380 ? 2 : 1);
        final width = (box.maxWidth - 16 * (columns - 1)) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final s in stations)
              SizedBox(
                width: width,
                child: MergeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Palette.mist, width: 2),
                        ),
                        child: Text(
                          s.station.id.replaceAll(RegExp(r'\D'), ''),
                          style: text.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700, height: 1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              // A break after the slash keeps the long name in its column.
                              s.station.name.replaceAll('/', '/​'),
                              style: text.bodyMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${minutesLabel(s.wait)} wait\n${minutesLabel(s.service)} service',
                              style: text.bodySmall?.copyWith(color: Palette.line),
                            ),
                            if (s.waitingNow > 0)
                              Text(
                                '${s.waitingNow} still waiting',
                                style: text.bodySmall?.copyWith(color: Palette.sky, fontWeight: FontWeight.w700),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
