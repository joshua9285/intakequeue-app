import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import '../theme.dart';
import '../widgets/shells.dart';
import '../widgets/ui.dart';

List<Widget> _exportButtons(BuildContext context) => [
  for (final f in ['PDF', 'Excel', 'CSV', 'Print'])
    OutlinedButton(onPressed: () => notConnected(context, 'Export $f'), child: Text(f)),
];

/// Fig. 18.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/reports',
    title: 'Operational reports',
    children: [
      const Notice('Sample numbers, not real records.'),
      Section('Filter', [
        FormGrid([
          DateField('From'),
          DateField('To'),
          AppSelect('Service', serviceNames),
          AppSelect('Station', stations),
        ], columns: 4),
      ]),
      FormGrid(const [
        StatBox('Patients', '132'),
        StatBox('Average queue wait', '18 min'),
        StatBox('Average total time', '46 min'),
        StatBox('Walk-in / booked', '70 / 30'),
      ], columns: 4, minWidth: 160),
      const Gap(),
      FormGrid(const [
        Section('Patient volume by day', [ChartPlaceholder('Bar chart')]),
        Section('Peak hours', [ChartPlaceholder('Bar chart')]),
        Section('Average wait by station', [
          SimpleTable(
            ['Station', 'Patients', 'Queue wait', 'Service time'],
            [
              ['Vital Signs', '132', '6 min', '3 min'],
              ['PhilHealth and Assessment', '120', '7 min', '5 min'],
              ['Consultation', '115', '14 min', '8 min'],
              ['Pharmacy', '80', '4 min', '2 min'],
            ],
          ),
        ]),
        Section('Reported separately', [
          SimpleTable(
            ['Status', 'Count'],
            [
              ['Skipped / not served', '4'],
              ['Left', '2'],
              ['Referred', '3'],
              ['Emergency', '1'],
              ['Encoded after outage', '0'],
              ['No-show', '5'],
            ],
          ),
        ]),
      ], minWidth: 380),
      Section('Export or print', [ButtonRow(_exportButtons(context))]),
    ],
  );
}

class ChartPlaceholder extends StatelessWidget {
  const ChartPlaceholder(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    height: 180,
    alignment: Alignment.center,
    color: AppColors.background,
    child: Text('$label goes here'),
  );
}

/// Counts of service use by barangay. Not disease rates.
class MapPage extends StatelessWidget {
  const MapPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/map',
    title: 'Barangay health service map',
    children: [
      const Notice('Simulated counts of service use. Not disease rates.'),
      Section('Filter', [
        FormGrid([
          DateField('From'),
          DateField('To'),
          AppSelect('Service', serviceNames),
          AppSelect('Data', const ['Pilot records', 'Simulated data'], value: 'Simulated data'),
        ], columns: 4),
      ]),
      Section('Service use by barangay', [
        FormGrid([
          for (final (i, b) in barangays.indexed)
            Container(
              height: 64,
              padding: const EdgeInsets.all(8),
              color: const [AppColors.background, AppColors.line, AppColors.light][i % 3],
              child: Text('$b\n${const [6, 14, 31][i % 3]}', overflow: TextOverflow.ellipsis, maxLines: 2),
            ),
        ], columns: 6, minWidth: 130),
        const Gap(),
        const Text('Lighter = fewer visits; darker = more visits. The real boundary map replaces these boxes.'),
      ]),
      const Section('Not on the map', [
        SimpleTable(
          ['Place', 'Visits'],
          [
            [outsideLuisiana, '8'],
            ['Unknown barangay', '0'],
          ],
        ),
      ]),
      Section('Export or print', [ButtonRow(_exportButtons(context))]),
    ],
  );
}

/// Fig. 19.
class PredictionPage extends StatelessWidget {
  const PredictionPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/prediction',
    title: 'Possible disease trend',
    children: [
      const Notice('Simulated data - possible trend for staff review - not a diagnosis', strong: true),
      Section('Choose', [
        FormGrid([
          AppSelect('Barangay', const ['All barangays', ...barangays]),
          AppSelect('Diagnosis category', const ['Acute Respiratory Infection', 'Hypertension', 'Other']),
          AppSelect('Simulated dataset', const ['Sample dataset']),
          AppField('Weeks to forecast', number: true, min: 1, max: 12),
        ], columns: 4),
        const Gap(),
        ButtonRow([FilledButton(onPressed: () => notConnected(context, 'Forecast'), child: const Text('Show possible trend'))]),
      ]),
      const Section('Result', [
        Text('Not enough data; no prediction.'),
        Gap(),
        ChartPlaceholder('Actual and forecast line chart'),
        Gap(),
        InfoRow('Method used', '-'),
        InfoRow('MAE, model', '-'),
        InfoRow('MAE, average', '-'),
        InfoRow('Mark', 'Possible increasing trend, for review (when it applies)'),
      ]),
      Section('Export or print', [ButtonRow(_exportButtons(context))]),
    ],
  );
}
