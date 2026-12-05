import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_dropdown.dart';
import '../../../data/models/reports.dart';

/// The "Sex" and "Age group" filters of the dashboard and the map. Both sit next to the other filters.
List<Widget> whoFilters({required ReportWho value, required ValueChanged<ReportWho> onChanged}) => [
  AppDropdown<String>(
    key: ValueKey(('sex', value.sex)),
    label: 'Sex',
    value: value.sex?.code ?? '',
    items: [('', 'All'), for (final s in PatientSex.values) (s.code, s.label)],
    onChanged: (c) => onChanged(value.copyWith(sex: PatientSex.values.where((s) => s.code == c).firstOrNull)),
  ),
  AppDropdown<String>(
    key: ValueKey(('age', value.ageGroup)),
    label: 'Age group',
    value: value.ageGroup?.code ?? '',
    items: [('', 'All ages'), for (final a in AgeGroup.values) (a.code, a.label)],
    onChanged: (c) => onChanged(value.copyWith(ageGroup: AgeGroup.values.where((a) => a.code == c).firstOrNull)),
  ),
];
