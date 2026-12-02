import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Create a patient account (Fig. 2). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Create a patient account',
      figures: 'Fig. 2',
      owner: Owner.jane,
      purpose: 'A patient makes an account for themself (the account holder) and enters basic information only.',
      checklist: [
        'Email and password (password at least 8 characters, typed twice)',
        'Basic information: last, first, middle name, suffix, birthdate, sex, barangay (23 + Outside Luisiana), purok or street, mobile number',
        'Guardian name and contact appear and become required when the patient is under 18',
        'Show the Data Privacy consent notice (AppText.consentNotice); the Create button stays off until the patient agrees',
        'No medical history, symptoms or screening questions (clinical information is staff-only)',
        'On success: Supabase sign-up, then insert the own patients row and patient_consents; go to the patient home',
        'Errors: email already used, weak password, required fields, invalid mobile number (core/utils/validators.dart)',
        'Possible duplicate (same name and birthdate) is flagged for the admin, not blocked',
      ],
      database: [
        'auth.signUp (metadata: account_type patient, mobile_number)',
        'patients (insert own row, relationship self)',
        'consent_notices, patient_consents',
        'ref_barangay',
      ],
      links: [PageLink('Back to log in', Routes.login)],
    ),
  );
}
