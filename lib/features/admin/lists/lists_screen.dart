import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';

/// Lists (Fig. 16). Owner: Jane Arianne A. Gaela.
/// Reference lists the RHU confirms: priority groups, diagnosis categories, barangays and purposes of visit.
/// They live in the database, not in code, so the RHU can change them without a new version of the app.
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> with LookupLoader {
  @override
  AdminSource get lookupSource => widget.source;

  @override
  Map<String, List<String>> get lookupTables => const {
    'services': ['sort_order'],
  };

  @override
  void initState() {
    super.initState();
    loadLookups();
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    return AdminPage(
      source: src,
      title: 'Lists',
      subtitle: 'Priority groups, diagnosis categories, barangays and purposes of visit.',
      children: [
        RecordSection(
          source: src,
          title: 'Priority groups',
          table: 'priority_groups',
          keyColumns: const ['priority_group_code'],
          orderBy: const ['label'],
          addLabel: 'Add a group',
          note: 'Senior citizen, person with disability and pregnant. Children are not a priority group. Staff confirm priority at the desk; the ages here are only hints.',
          initialForAdd: () => {'is_active': true, 'status': 'to_confirm'},
          itemName: (r) => '${r['label']}',
          tracksRhuConfirmation: true,
          check: ageRangeCheck,
          autoKey: codeFromName('priority_group_code', 'label', upper: true),
          columns: [
            RecordColumn('Group', (r) => '${r['label']}'),
            RecordColumn('Age hint', (r) => _ageHint(r['min_age_years'], r['max_age_years'])),
            RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
          ],
          fields: () => [
            FieldSpec(
              'priority_group_code',
              'Code',
              lockedWhenEditing: true,
              helper: codeHelper('PWD'),
              pattern: RegExp(r'^[A-Za-z0-9_-]+$'),
              patternMessage: 'Letters, numbers, dash or underscore only',
            ),
            const FieldSpec('label', 'Name', required: true),
            const FieldSpec('min_age_years', 'Minimum age', kind: FieldKind.integer, min: 0, max: 130),
            const FieldSpec('max_age_years', 'Maximum age', kind: FieldKind.integer, min: 0, max: 130),
            const FieldSpec(
              'status',
              'RHU confirmation',
              kind: FieldKind.choice,
              choices: confirmationChoices,
              required: true,
            ),
            const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
          ],
        ),
        RecordSection(
          source: src,
          title: 'Diagnosis categories',
          table: 'ref_morbidity_fhsis42',
          keyColumns: const ['morbidity_id'],
          orderBy: const ['fhsis_no'],
          addLabel: 'Add a category',
          note:
              'Health staff choose one at Consultation. The prediction panel counts cases by these categories. '
              'They follow the FHSIS list: the DOH health report form the RHU fills in, which numbers them.',
          initialForAdd: () => {'is_active': true},
          itemName: (r) => '${r['disease_condition']}',
          autoKey: nextCode('morbidity_id', 'M'),
          columns: [
            RecordColumn('No.', (r) => '${r['fhsis_no']}'),
            RecordColumn('Category', (r) => '${r['disease_condition']}'),
            RecordColumn('ICD-10 group', (r) => '${r['icd10_code'] ?? ''}'),
            RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
          ],
          fields: () => [
            FieldSpec(
              'morbidity_id',
              'Code',
              lockedWhenEditing: true,
              helper: '${codeHelper('M43')} Or type M and two digits.',
              pattern: RegExp(r'^M[0-9]{2}$'),
              patternMessage: 'M and two digits, like M07',
            ),
            const FieldSpec(
              'fhsis_no',
              'Number in the FHSIS list',
              kind: FieldKind.integer,
              required: true,
              min: 1,
              max: 999,
              helper: 'Its number on the DOH FHSIS report form. The list is shown in this order.',
            ),
            const FieldSpec('disease_condition', 'Category', required: true),
            const FieldSpec(
              'icd10_code',
              'ICD-10 group (optional)',
              helper: 'The international disease code group, like J00-J06, if the RHU uses one. Leave empty if not.',
            ),
            const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
          ],
        ),
        RecordSection(
          source: src,
          title: 'Barangays',
          table: 'ref_barangay',
          keyColumns: const ['psgc10'],
          orderBy: const ['sort_order', 'barangay_name'],
          addLabel: 'Add a barangay',
          note:
              '23 barangays of Luisiana plus Outside Luisiana. Used on registration and on the barangay map. '
              'The PSGC code is the official number the PSA gives each barangay.',
          initialForAdd: () => {'is_active': true},
          itemName: (r) => '${r['barangay_name']}',
          columns: [
            RecordColumn('PSGC code', (r) => '${r['psgc10']}'),
            RecordColumn('Barangay', (r) => '${r['barangay_name']}'),
            RecordColumn('Poblacion', (r) => yesNo(r['is_poblacion'])),
            RecordColumn('Outside Luisiana', (r) => yesNo(r['is_outside_luisiana'])),
            RecordColumn('Order', (r) => '${r['sort_order'] ?? ''}'),
            RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
          ],
          fields: () => [
            FieldSpec(
              'psgc10',
              'PSGC code',
              required: true,
              lockedWhenEditing: true,
              helper: 'The 10-digit PSGC code from the PSA list. It cannot change later.',
              pattern: RegExp(r'^[0-9]{10}$'),
              patternMessage: 'Exactly 10 digits',
            ),
            const FieldSpec('barangay_name', 'Barangay', required: true),
            const FieldSpec(
              'is_poblacion',
              'Poblacion',
              kind: FieldKind.flag,
              helper: 'Part of the town centre, like Zone 1 to Zone 8.',
            ),
            const FieldSpec('is_outside_luisiana', 'Outside Luisiana', kind: FieldKind.flag),
            const FieldSpec(
              'sort_order',
              'Order in lists',
              kind: FieldKind.integer,
              min: 0,
              max: 999,
              initial: 0,
              helper: 'Lower numbers come first when a patient picks a barangay.',
            ),
            const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
          ],
        ),
        if (lookupError != null)
          PageError(lookupError!, onRetry: loadLookups)
        else if (lookups != null)
          RecordSection(
            source: src,
            title: 'Purposes of visit',
            table: 'visit_purposes',
            keyColumns: const ['purpose_code'],
            orderBy: const ['sort_order', 'label'],
            addLabel: 'Add a purpose',
            note: 'What a patient picks when booking, like check-up or vaccination. It suggests a service; nurses and doctors do the assessment.',
            initialForAdd: () => {'is_active': true},
            autoKey: codeFromName('purpose_code', 'label'),
            columns: [
              RecordColumn('Purpose', (r) => '${r['label']}'),
              RecordColumn(
                'Suggested service',
                (r) => r['service_id'] == null
                    ? 'Patient chooses'
                    : nameIn(lookups!['services']!, 'service_id', r['service_id']),
              ),
              RecordColumn('Urgent', (r) => yesNo(r['is_urgent'])),
              RecordColumn('Asks for details', (r) => yesNo(r['asks_details'])),
              RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
            ],
            fields: () => [
              FieldSpec(
                'purpose_code',
                'Code',
                lockedWhenEditing: true,
                helper: codeHelper('check_up'),
                pattern: RegExp(r'^[a-z0-9_]+$'),
                patternMessage: 'Small letters, numbers and underscore only',
              ),
              const FieldSpec('label', 'Purpose', required: true),
              FieldSpec(
                'service_id',
                'Suggested service',
                kind: FieldKind.choice,
                emptyChoice: 'Patient chooses',
                choices: choicesFrom('services', 'service_id'),
              ),
              const FieldSpec(
                'sort_order',
                'Order',
                kind: FieldKind.integer,
                min: 0,
                max: 999,
                initial: 0,
                helper: 'Lower numbers come first when a patient picks a purpose.',
              ),
              const FieldSpec('is_urgent', 'Urgent: tell the patient to come at once', kind: FieldKind.flag),
              const FieldSpec('asks_details', 'Ask the patient for details', kind: FieldKind.flag),
              const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
            ],
          ),
      ],
    );
  }
}

String _ageHint(Object? min, Object? max) {
  if (min == null && max == null) return '';
  if (max == null) return '$min and older';
  if (min == null) return 'up to $max';
  return '$min to $max';
}
