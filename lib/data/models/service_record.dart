/// What the "Serving a patient" screen shows and saves (Fig. 12).
///
/// Each station records only its own part: vital signs at Station 1, the PhilHealth check at
/// Station 2, the diagnosis category at Consultation, and whether medicine was given at Pharmacy.
/// Not a full treatment record: no prescriptions and no free-text notes.
library;

/// The four kinds of RHU station (`stations.station_kind`).
enum StationKind {
  vitalSigns('vital_signs'),
  assessment('assessment'),
  consultation('consultation'),
  pharmacy('pharmacy');

  const StationKind(this.dbValue);

  final String dbValue;

  static StationKind? fromDb(String? value) => values.where((k) => k.dbValue == value).firstOrNull;
}

/// One station of the visit's route (a row of `queue_entries`).
class RouteStep {
  const RouteStep({
    required this.entryId,
    required this.stationId,
    required this.stationName,
    required this.stepOrder,
    required this.status,
    this.statusReason,
  });

  final int entryId;
  final String stationId;
  final String stationName;
  final int stepOrder;

  /// Database `queue_status`: pending, waiting, called, in_service, completed, skipped,
  /// transferred, not_needed or cancelled.
  final String status;
  final String? statusReason;
}

/// One service of the visit (a row of `visit_services`).
class VisitService {
  const VisitService({required this.serviceId, required this.name, this.requiresDiagnosis = false});

  final String serviceId;
  final String name;

  /// True when Consultation cannot be finished without a diagnosis category.
  final bool requiresDiagnosis;
}

/// A service that can be added to the visit.
class ServiceOption {
  const ServiceOption({required this.serviceId, required this.letter, required this.name});

  final String serviceId;
  final String letter;
  final String name;
}

/// One of the diagnosis categories (`ref_morbidity_fhsis42`).
class DiagnosisCategory {
  const DiagnosisCategory({required this.id, required this.name});

  final String id;
  final String name;
}

/// The visit as one station sees it.
class ServiceVisit {
  const ServiceVisit({
    required this.visitId,
    required this.status,
    required this.stationId,
    required this.stationName,
    required this.stationKind,
    required this.route,
    required this.services,
    this.queueLabel,
    this.patientName,
    this.ageYears,
    this.sex,
    this.barangay,
    this.priorityLabel,
  });

  final int visitId;

  /// Database `visit_status`: active, completed, referred, left, incomplete or cancelled.
  final String status;
  final String stationId;
  final String stationName;
  final StationKind? stationKind;
  final List<RouteStep> route;
  final List<VisitService> services;
  final String? queueLabel;
  final String? patientName;
  final int? ageYears;

  /// Database `sex`: M or F.
  final String? sex;
  final String? barangay;

  /// Set only when the desk confirmed a priority group.
  final String? priorityLabel;

  bool get isActive => status == 'active';

  /// This station's step while the patient is being served here.
  RouteStep? get servingHere => route.where((s) => s.stationId == stationId && s.status == 'in_service').firstOrNull;

  /// This station's step while the patient is called here but not yet served.
  RouteStep? get calledHere => route.where((s) => s.stationId == stationId && s.status == 'called').firstOrNull;

  bool get requiresDiagnosis => services.any((s) => s.requiresDiagnosis);
}

/// Station 1. Every field is optional.
class VitalSigns {
  const VitalSigns({
    this.systolic,
    this.diastolic,
    this.temperatureC,
    this.pulse,
    this.respiratoryRate,
    this.weightKg,
    this.heightCm,
  });

  final int? systolic;
  final int? diastolic;
  final double? temperatureC;
  final int? pulse;
  final int? respiratoryRate;
  final double? weightKg;
  final double? heightCm;

  bool get isEmpty =>
      [systolic, diastolic, temperatureC, pulse, respiratoryRate, weightKg, heightCm].every((v) => v == null);

  @override
  bool operator ==(Object other) =>
      other is VitalSigns &&
      other.systolic == systolic &&
      other.diastolic == diastolic &&
      other.temperatureC == temperatureC &&
      other.pulse == pulse &&
      other.respiratoryRate == respiratoryRate &&
      other.weightKg == weightKg &&
      other.heightCm == heightCm;

  @override
  int get hashCode => Object.hash(systolic, diastolic, temperatureC, pulse, respiratoryRate, weightKg, heightCm);
}

/// The plausible ranges. Same as the database checks; they only catch typing errors such as 375 °C.
abstract final class VitalRanges {
  static const systolic = (min: 40, max: 300);
  static const diastolic = (min: 20, max: 200);
  static const temperatureC = (min: 30, max: 45);
  static const pulse = (min: 20, max: 300);
  static const respiratoryRate = (min: 5, max: 120);
  static const weightKg = (min: 0.3, max: 400);
  static const heightCm = (min: 20, max: 250);
}

/// PhilHealth membership as found in the PhilHealth Check Utility (`philhealth_membership`).
enum Membership {
  member('member', 'Member'),
  dependent('dependent', 'Dependent'),
  none('none', 'Not a member'),
  unknown('unknown', 'Not known yet');

  const Membership(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static Membership fromDb(String? value) => values.where((m) => m.dbValue == value).firstOrNull ?? unknown;
}

/// Station 2: status fields only. Non-members are still served; no photo is stored.
class AssessmentRecord {
  const AssessmentRecord({
    this.membership = Membership.unknown,
    this.verified = false,
    this.assessmentDone = false,
    this.photoConsent,
  });

  final Membership membership;

  /// Checked in the PhilHealth Check Utility.
  final bool verified;
  final bool assessmentDone;

  /// Null while not asked.
  final bool? photoConsent;

  @override
  bool operator ==(Object other) =>
      other is AssessmentRecord &&
      other.membership == membership &&
      other.verified == verified &&
      other.assessmentDone == assessmentDone &&
      other.photoConsent == photoConsent;

  @override
  int get hashCode => Object.hash(membership, verified, assessmentDone, photoConsent);
}

/// Consultation: the diagnosis category chosen by the health professional, and whether medicine
/// was prescribed. "No" makes Pharmacy Not needed when the station is finished.
class ConsultationRecord {
  const ConsultationRecord({this.diagnosisId, this.medicinePrescribed});

  final String? diagnosisId;
  final bool? medicinePrescribed;

  @override
  bool operator ==(Object other) =>
      other is ConsultationRecord && other.diagnosisId == diagnosisId && other.medicinePrescribed == medicinePrescribed;

  @override
  int get hashCode => Object.hash(diagnosisId, medicinePrescribed);
}

/// Everything recorded for the visit that this login may read. A part is null when nothing is
/// saved yet, or when row level security hides it (front desk and admin see no clinical values).
class ServiceRecord {
  const ServiceRecord({required this.visit, this.vitals, this.assessment, this.consultation, this.medicineGiven});

  final ServiceVisit visit;
  final VitalSigns? vitals;
  final AssessmentRecord? assessment;
  final ConsultationRecord? consultation;

  /// Pharmacy: whether medicine was given (`dispensings.is_dispensed`).
  final bool? medicineGiven;
}
