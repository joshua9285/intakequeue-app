import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Serving a patient (Fig. 12). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ServiceScreen extends StatelessWidget {
  const ServiceScreen({super.key, required this.stationId, required this.visitId});

  final String stationId;
  final String visitId;

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    ScreenSpec(
      title: 'Serving a patient',
      figures: 'Fig. 12',
      owner: Owner.mark,
      purpose: 'What the station does while serving: vitals, diagnosis category at Consultation, then finish or change the route.',
      checklist: [
        'Patient header: queue number, name, age, sex, barangay, service, priority',
        'Station 1: optional vitals (BP, temperature, pulse, respiratory rate, weight, height) with range checks',
        'Consultation: diagnosis category (only staff with can_enter_diagnosis; one per visit)',
        'Add another service (its stations join the route, same number)',
        'Skip Pharmacy when no medicine is needed (cancel that step with a reason)',
        'Refer elsewhere (remaining steps cancelled)',
        'Finish this station: the number moves to the next station\'s queue; last station completes the visit',
        'No prescriptions, no free-text medical record (out of scope)',
      ],
      database: [
        'vital_signs',
        'consultations, consultation_diagnoses (ref_morbidity_fhsis)',
        'add_visit_service(visit_id, service_id)',
        'refer_patient(visit_id, facility, reason)',
        'complete_step(entry_id)',
      ],
      links: [PageLink('Back to the queue', Routes.station(stationId))],
    ),
  );
}
