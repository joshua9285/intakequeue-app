// Placeholder content so the pages can be seen before they are connected to
// Supabase. No real patients. Replace each list with a query.

typedef Service = ({
  String id,
  String letter,
  String name,
  String schedule,
  String route,
  String minutes,
});

const List<Service> services = [
  (id: 'S01', letter: 'A', name: 'General Medicine / Consultation', schedule: 'Mon-Fri 8:00 AM-4:00 PM', route: '1-2-3-4', minutes: '3-5-8-2'),
  (id: 'S02', letter: 'B', name: 'NCD / Maintenance Meds', schedule: 'Tue 8:00 AM-4:00 PM', route: '1-2-3-4', minutes: '3-5-10-3'),
  (id: 'S03', letter: 'C', name: 'Immunization of Babies', schedule: 'Wed 8:00 AM-12:00 NN', route: '1-2-3', minutes: '3-5-5'),
  (id: 'S04', letter: 'D', name: 'Pediatrics', schedule: 'Wed 9:00 AM-12:00 NN', route: '1-2-3-4', minutes: '3-5-10-2'),
  (id: 'S05', letter: 'E', name: 'Prenatal and Postnatal Check-up', schedule: 'Thu 8:00 AM-12:00 NN', route: '1-2-3-4', minutes: '3-5-12-2'),
  (id: 'S06', letter: 'F', name: 'Dental', schedule: 'Mon-Fri 8:00 AM-12:00 NN', route: '1-2-3-4', minutes: '3-5-25-2'),
  (id: 'S07', letter: 'G', name: 'Animal Bite Treatment Center', schedule: 'Mon-Fri 8:00 AM-4:00 PM', route: '1-2-3-4', minutes: '3-5-10-5'),
  (id: 'S08', letter: 'H', name: 'Tuberculosis (TB DOTS)', schedule: 'Mon-Fri 8:00 AM-4:00 PM', route: '1-2-3-4', minutes: '3-5-10-5'),
  (id: 'S09', letter: 'J', name: 'Teenage Center', schedule: 'Mon, Wed, Fri 1:00-5:00 PM', route: '1-2-3', minutes: '3-5-20'),
  (id: 'S10', letter: 'K', name: 'Laboratory', schedule: 'Mon-Fri 8:00 AM-3:30 PM', route: '2-3', minutes: '5-5'),
  (id: 'S11', letter: 'L', name: 'PhilHealth YAKAP Registration', schedule: 'Mon-Fri 8:00 AM-4:00 PM', route: '2', minutes: '10'),
  (id: 'S12', letter: 'M', name: 'PhilHealth YAKAP Gamot', schedule: 'Mon-Fri 4:00-5:00 PM', route: '2-4', minutes: '3-5'),
  (id: 'S13', letter: 'N', name: 'Pre-Marriage Orientation and Counselling', schedule: 'Tue 8:00 AM-12:00 NN', route: '3', minutes: '30'),
  (id: 'S14', letter: 'P', name: 'Family Planning', schedule: 'Tue-Fri 1:00-4:00 PM', route: '1-2-3-4', minutes: '3-5-15-3'),
  (id: 'S15', letter: 'Q', name: 'Cervical Cancer Screening', schedule: 'Fri 1:00-4:00 PM', route: '1-2-3', minutes: '3-5-15'),
  (id: 'S16', letter: 'R', name: 'Implant', schedule: 'Fri 1:00-4:00 PM', route: '1-2-3', minutes: '3-5-25'),
  (id: 'S17', letter: 'S', name: 'Sanitary Department', schedule: 'Mon-Fri 8:00 AM-4:00 PM', route: '3', minutes: '10'),
  (id: 'S18', letter: 'T', name: 'Pharmacy', schedule: 'Mon-Fri 8:00 AM-4:00 PM', route: '4', minutes: '2'),
  (id: 'S19', letter: 'U', name: 'Birthing Facility', schedule: 'Mon-Sun, 24 hours', route: '1-3', minutes: '5-60'),
  (id: 'S20', letter: 'V', name: 'General Health Assessment and Physical Examination', schedule: 'Mon, Wed, Fri 1:00-5:00 PM', route: '1-2-3', minutes: '3-5-15'),
  (id: 'S21', letter: 'W', name: 'Psychosocial Risk Assessment and Counseling', schedule: 'Mon, Wed, Fri 1:00-5:00 PM', route: '1-3', minutes: '3-30'),
  (id: 'S22', letter: 'X', name: 'Adolescent Immunization', schedule: 'Mon, Wed, Fri 1:00-5:00 PM', route: '1-2-3', minutes: '3-5-5'),
  (id: 'S23', letter: 'Y', name: 'Micronutrient Supplementation', schedule: 'Mon, Wed, Fri 1:00-5:00 PM', route: '1-3-4', minutes: '3-10-2'),
  (id: 'S24', letter: 'Z', name: 'Reproductive Health Assessment and Counseling', schedule: 'Mon, Wed, Fri 1:00-5:00 PM', route: '1-2-3', minutes: '3-5-15'),
];

List<String> get serviceNames => [for (final s in services) s.name];
String serviceName(String id) => services.firstWhere((s) => s.id == id).name;

/// `serviceId` is null when the patient chooses the service.
typedef Purpose = ({String label, String? serviceId, bool urgent, bool details});

const List<Purpose> purposes = [
  (label: 'Check-up / consultation', serviceId: 'S01', urgent: false, details: false),
  (label: 'Cough, cold or fever, and wants medicine', serviceId: 'S01', urgent: false, details: false),
  (label: 'Other illness or body pain', serviceId: 'S01', urgent: false, details: true),
  (label: 'Refill of maintenance medicine', serviceId: 'S02', urgent: false, details: false),
  (label: 'Get prescribed medicine', serviceId: 'S18', urgent: false, details: false),
  (label: 'Vaccination of a baby', serviceId: 'S03', urgent: false, details: false),
  (label: 'Child check-up', serviceId: 'S04', urgent: false, details: false),
  (label: 'Pregnancy or after-birth check-up', serviceId: 'S05', urgent: false, details: false),
  (label: 'Tooth problem', serviceId: 'S06', urgent: false, details: false),
  (label: 'Follow-up animal bite vaccine', serviceId: 'S07', urgent: false, details: false),
  (label: 'Animal bite, new', serviceId: 'S07', urgent: true, details: false),
  (label: 'TB check-up or medicine', serviceId: 'S08', urgent: false, details: false),
  (label: 'Family planning', serviceId: 'S14', urgent: false, details: false),
  (label: 'Laboratory test', serviceId: 'S10', urgent: false, details: false),
  (label: 'PhilHealth YAKAP registration', serviceId: 'S11', urgent: false, details: false),
  (label: 'Medical certificate or permit', serviceId: 'S17', urgent: false, details: false),
  (label: 'In labor / giving birth', serviceId: 'S19', urgent: true, details: false),
  (label: 'Other', serviceId: null, urgent: false, details: true),
];

const barangays = [
  'Barangay Zone I', 'Barangay Zone II', 'Barangay Zone III', 'Barangay Zone IV',
  'Barangay Zone V', 'Barangay Zone VI', 'Barangay Zone VII', 'Barangay Zone VIII',
  'De La Paz', 'San Antonio', 'San Buenaventura', 'San Diego', 'San Isidro',
  'San Jose', 'San Juan', 'San Luis', 'San Pablo', 'San Pedro', 'San Rafael',
  'San Roque', 'San Salvador', 'Santo Domingo', 'Santo Tomas',
];
const outsideLuisiana = 'Outside Luisiana';
const barangayChoices = [...barangays, outsideLuisiana];

const stations = [
  'Station 1: Vital Signs',
  'Station 2: PhilHealth and Assessment',
  'Station 3: Consultation',
  'Station 4: Pharmacy',
];

const priorityGroups = ['Senior citizen', 'PWD', 'Pregnant'];
const relationships = ['Child', 'Spouse', 'Parent', 'Sibling', 'Grandchild', 'Grandparent', 'Ward', 'Other'];
const civilStatuses = ['Single', 'Married', 'Widowed', 'Separated', 'Annulled', 'Live-in', 'Unknown'];
const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const disruptionKinds = [
  'Earthquake', 'Fire', 'Typhoon or flood', 'Power outage', 'System down', 'Staff unavailable', 'Other',
];

const conditions = [
  'Allergy', 'Asthma', 'Cancer', 'Cerebrovascular Disease', 'Coronary Artery Disease', 'Diabetes Mellitus',
  'Emphysema', 'Epilepsy / Seizure Disorder', 'Hepatitis', 'Hyperlipidemia', 'Hypertension', 'Peptic Ulcer',
  'Pneumonia', 'Thyroid Disease', 'Pulmonary TB', 'Extra PTB', 'UTI', 'Mental Illness', 'Others', 'None',
];

const vaccines = {
  'Children': ['BCG', 'OPV', 'PENTA', 'HEPA', 'Measles / MR / MMR', 'Varicella'],
  'Adult': ['HPV', 'MMR'],
  'Pregnant': ['Tetanus Toxoid'],
  'Elderly and immunocompromised': ['PneumoVac', 'FluVac'],
};

const examFindings = {
  'A. HEENT': ['Essentially Normal', 'Abnormal Pupillary Reaction', 'Cervical Lymphadenopathy', 'Dry Mucous Membrane', 'Icteric Sclerae', 'Pale Conjunctiva', 'Sunken Eyeballs', 'Sunken Fontanelle', 'Others'],
  'B. Chest / Breast / Lungs': ['Essentially Normal', 'Asymmetrical Chest Expansion', 'Decreased Breath Sounds', 'Wheezes', 'Lump over Breast', 'Crackles / Rales', 'Retractions', 'Others'],
  'C. Heart': ['Essentially Normal', 'Displaced Apex Beat', 'Heaves / Thrills', 'Irregular Rhythm', 'Muffled Heart Sound', 'Murmurs', 'Pericardial Bulge', 'Others'],
  'D. Abdomen': ['Essentially Normal', 'Abdominal Rigidity', 'Abdominal Tenderness', 'Hyperactive Bowel Sounds', 'Palpable Mass(es)', 'Tympanic / Dull Abdomen', 'Uterine Contraction', 'Others'],
  'E. Genitourinary': ['Essentially Normal', 'Blood Stained in Exam Finger', 'Cervical Dilatation', 'Presence of Abnormal Discharge', 'Others'],
  'F. Digital Rectal': ['Essentially Normal', 'Enlarged Prostate', 'Mass', 'Hemorrhoids', 'Pus', 'Not Applicable', 'Others'],
  'G. Skin / Extremities': ['Essentially Normal', 'Clubbing', 'Cold Clammy', 'Cyanosis / Mottled Skin', 'Edema / Swelling', 'Decreased Mobility', 'Pale Nailbeds', 'Weak Pulses', 'Others'],
  'H. Neurological': ['Essentially Normal', 'Abnormal Gait', 'Abnormal Position Sense', 'Abnormal Sensation', 'Abnormal Reflex(es)', 'Poor / Altered Memory', 'Poor Muscle Tone / Strength', 'Poor Coordination', 'Others'],
};

// Sample rows ----------------------------------------------------------------

const familyMembers = [
  ['P-000001', 'Sample Patient', 'Self', 'Adult'],
  ['P-000002', 'Sample Child', 'Child', 'Below 18'],
];

const slots = [
  ['8:00-9:00 AM', 0, ''],
  ['9:00-10:00 AM', 3, '9:24 AM'],
  ['10:00-11:00 AM', 5, '10:08 AM'],
  ['1:00-2:00 PM', 6, '1:00 PM'],
];

/// Reference, service, date and time, queue number, status.
const appointments = [
  ['IQ-000123', 'General Medicine / Consultation', 'Today, 9:24 AM', 'A-016', 'Booked'],
  ['IQ-000131', 'Dental', 'Next Friday, 8:00 AM', 'F-001', 'Please reschedule'],
  ['IQ-000098', 'Prenatal and Postnatal Check-up', 'Oct 29', 'E-004', 'Completed'],
  ['IQ-000085', 'Laboratory', 'Oct 2', 'K-002', 'Cancelled'],
  ['IQ-000071', 'Dental', 'Sep 8', 'F-007', 'No-show'],
];

/// Queue number, kind, waiting time, priority.
const stationQueue = [
  ['A-014', 'Booked', '8 min', 'Senior citizen'],
  ['A-015', 'Walk-in', '6 min', ''],
  ['A-016', 'Booked', '4 min', ''],
  ['E-003', 'Walk-in', '1 min', ''],
];

/// Station, now serving, next numbers, state.
const board = [
  ['Vital Signs', 'A-017', 'A-018, E-004', ''],
  ['PhilHealth and Assessment', 'A-015', 'A-016', ''],
  ['Consultation', 'A-014', 'E-003, A-013', ''],
  ['Pharmacy', '-', 'A-011, A-012', 'Paused'],
];

/// Patient number, name, birthdate, barangay, contact.
const patients = [
  ['P-000001', 'Sample Patient', '1990-01-01', 'San Isidro', '0917 000 0001'],
  ['P-000002', 'Sample Child', '2018-05-05', 'San Isidro', '0917 000 0001'],
  ['P-000003', 'Sample Senior', '1955-03-03', 'De La Paz', '0917 000 0003'],
];
