import '../models/service_record.dart';
import '../models/station_queue.dart' show QueueActionException;
import 'service_record_source.dart';

/// Made-up records for building and testing the "Serving a patient" screen without a database.
/// It follows the same rules as the database: a diagnosis before Consultation is finished (for
/// services that need one), "no medicine" makes Pharmacy Not needed, a referral cancels the rest of
/// the route, and changing a saved record needs a reason. No real people: "Sample Patient N".
class SampleServiceRecordSource implements ServiceRecordSource {
  static const _stations = [
    (id: 'ST1', name: 'Vital Signs', kind: StationKind.vitalSigns),
    (id: 'ST2', name: 'PhilHealth and Assessment', kind: StationKind.assessment),
    (id: 'ST3', name: 'Consultation', kind: StationKind.consultation),
    (id: 'ST4', name: 'Pharmacy', kind: StationKind.pharmacy),
  ];

  /// Letter, id, name, needs a diagnosis, route.
  static const _services = [
    (letter: 'A', id: 'GENMED', name: 'General Medicine / Consultation', dx: true, route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'C', id: 'IMMUN', name: 'Immunization of Babies', dx: false, route: ['ST1', 'ST2', 'ST3']),
    (letter: 'F', id: 'DENTAL', name: 'Dental', dx: false, route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'K', id: 'LAB', name: 'Laboratory', dx: false, route: ['ST2', 'ST3']),
    (letter: 'T', id: 'PHARM', name: 'Pharmacy', dx: false, route: ['ST4']),
  ];

  static const _categories = [
    DiagnosisCategory(id: 'M01', name: 'Acute Bloody Diarrhea'),
    DiagnosisCategory(id: 'M02', name: 'Acute Febrile Illness'),
    DiagnosisCategory(id: 'M05', name: 'Acute Lower Respiratory Tract Infection'),
    DiagnosisCategory(id: 'M06', name: 'Animal Bites'),
    DiagnosisCategory(id: 'M20', name: 'Hypertension'),
    DiagnosisCategory(id: 'M30', name: 'Urinary Tract Infection'),
  ];

  final _visits = <int, _Visit>{};
  var _nextEntry = 1;

  @override
  bool get isSample => true;

  /// Makes the visit on first sight: a General Medicine patient who reached [stationId] in route order.
  _Visit _visit(int visitId, String stationId) => _visits.putIfAbsent(visitId, () {
    final here = _stations.indexWhere((s) => s.id == stationId);
    final v = _Visit(visitId, number: visitId % 100);
    v.services.add(_services.first.id);
    for (final (i, s) in _stations.indexed) {
      final status = here < 0
          ? (i == 0 ? 'waiting' : 'pending')
          : (i < here ? 'completed' : (i == here ? 'in_service' : 'pending'));
      v.route.add(_Step(_nextEntry++, s.id, i + 1, status));
    }
    return v;
  });

  _Visit _existing(int visitId) {
    final v = _visits[visitId];
    if (v == null) throw const QueueActionException('This visit was not found.');
    return v;
  }

  @override
  Future<ServiceRecord> record(int visitId, String stationId) async {
    final v = _visit(visitId, stationId);
    final station = _stations.where((s) => s.id == stationId).firstOrNull;
    if (station == null) throw const QueueActionException('This station does not exist.');
    return ServiceRecord(
      visit: ServiceVisit(
        visitId: v.id,
        status: v.status,
        stationId: station.id,
        stationName: station.name,
        stationKind: station.kind,
        queueLabel: 'A-${v.number.toString().padLeft(3, '0')}',
        patientName: 'Sample Patient ${v.number}',
        ageYears: 34,
        sex: 'F',
        barangay: 'Zone 3',
        priorityLabel: null,
        services: [
          for (final id in v.services)
            for (final s in _services.where((s) => s.id == id))
              VisitService(serviceId: s.id, name: s.name, requiresDiagnosis: s.dx),
        ],
        route: [
          for (final step in v.route)
            RouteStep(
              entryId: step.id,
              stationId: step.stationId,
              stationName: _stations.firstWhere((s) => s.id == step.stationId).name,
              stepOrder: step.order,
              status: step.status,
              statusReason: step.reason,
            ),
        ],
      ),
      vitals: v.vitals,
      assessment: v.assessment,
      consultation: v.consultation,
      medicineGiven: v.medicineGiven,
    );
  }

  @override
  Future<List<DiagnosisCategory>> diagnosisCategories() async => _categories;

  @override
  Future<List<ServiceOption>> services() async => [
    for (final s in _services) ServiceOption(serviceId: s.id, letter: s.letter, name: s.name),
  ];

  /// Same rule as the database trigger: a saved record changes only with a new reason.
  static void _needReason(Object? saved, Object next, String? reason) {
    if (saved != null && saved != next && (reason ?? '').trim().isEmpty) {
      throw const QueueActionException('A correction reason is required to change this record');
    }
  }

  static void _needActive(_Visit v) {
    if (v.status != 'active') throw const QueueActionException('This visit is closed');
  }

  @override
  Future<void> saveVitals(int visitId, VitalSigns vitals, {String? correctionReason}) async {
    final v = _existing(visitId);
    _needReason(v.vitals, vitals, correctionReason);
    final s = vitals.systolic, d = vitals.diastolic;
    if ((s == null) != (d == null)) throw const QueueActionException('Enter both blood pressure numbers, or neither.');
    if (s != null && d != null && s <= d) {
      throw const QueueActionException('The upper blood pressure number must be higher.');
    }
    v.vitals = vitals;
  }

  @override
  Future<void> saveAssessment(int visitId, AssessmentRecord record, {String? correctionReason}) async {
    final v = _existing(visitId);
    _needReason(v.assessment, record, correctionReason);
    v.assessment = record;
  }

  @override
  Future<void> saveConsultation(int visitId, ConsultationRecord record, {String? correctionReason}) async {
    final v = _existing(visitId);
    _needReason(v.consultation, record, correctionReason);
    v.consultation = record;
  }

  @override
  Future<void> saveMedicineGiven(int visitId, bool given, {String? correctionReason}) async {
    final v = _existing(visitId);
    _needReason(v.medicineGiven, given, correctionReason);
    v.medicineGiven = given;
  }

  @override
  Future<void> addService(int visitId, String serviceId) async {
    final v = _existing(visitId);
    _needActive(v);
    final svc = _services.where((s) => s.id == serviceId).firstOrNull;
    if (svc == null) throw const QueueActionException('This service is not available');
    if (v.services.contains(serviceId)) throw const QueueActionException(QueueActionException.duplicate);
    v.services.add(serviceId);
    // Stations still ahead are not repeated; vital signs and assessment are done once per visit.
    for (final id in svc.route) {
      final kind = _stations.firstWhere((s) => s.id == id).kind;
      final onRoute = v.route.any(
        (q) =>
            q.stationId == id &&
            (_open.contains(q.status) ||
                (q.status == 'completed' && (kind == StationKind.vitalSigns || kind == StationKind.assessment))),
      );
      if (!onRoute) v.route.add(_Step(_nextEntry++, id, _stations.indexWhere((s) => s.id == id) + 1, 'pending'));
    }
    v.route.sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.id.compareTo(b.id));
    _activateNext(v);
  }

  static const _open = ['pending', 'waiting', 'called', 'in_service', 'skipped'];

  @override
  Future<void> refer(int visitId, {required String facility, required String reason}) async {
    final v = _existing(visitId);
    _needActive(v);
    if (facility.trim().isEmpty || reason.trim().isEmpty) throw const QueueActionException('A reason is required');
    for (final q in v.route) {
      if (q.status == 'in_service') {
        q.status = 'completed';
      } else if (['pending', 'waiting', 'called', 'skipped'].contains(q.status)) {
        q
          ..status = 'cancelled'
          ..reason = 'Referred';
      }
    }
    v.status = 'referred';
  }

  @override
  Future<void> finishStep(int entryId) async {
    final v = _visits.values.where((v) => v.route.any((q) => q.id == entryId)).firstOrNull;
    if (v == null) throw const QueueActionException('Queue entry not found');
    final step = v.route.firstWhere((q) => q.id == entryId);
    final kind = _stations.firstWhere((s) => s.id == step.stationId).kind;
    final needsDx = v.services.any((id) => _services.any((s) => s.id == id && s.dx));
    if (kind == StationKind.consultation && needsDx && v.consultation?.diagnosisId == null) {
      throw const QueueActionException('Record the diagnosis category first');
    }
    step.status = 'completed';
    if (kind == StationKind.consultation && v.consultation?.medicinePrescribed == false) {
      for (final q in v.route.where((q) => q.stationId == 'ST4' && q.status == 'pending')) {
        q
          ..status = 'not_needed'
          ..reason = 'No medicine prescribed';
      }
    }
    if (!_activateNext(v)) v.status = 'completed';
  }

  /// Puts the first pending step in line, unless the patient is already somewhere. False when none is left.
  static bool _activateNext(_Visit v) {
    if (v.route.any((q) => ['waiting', 'called', 'in_service', 'skipped'].contains(q.status))) return true;
    final next = v.route.where((q) => q.status == 'pending').firstOrNull;
    if (next == null) return false;
    next.status = 'waiting';
    return true;
  }
}

class _Visit {
  _Visit(this.id, {required this.number});

  final int id;
  final int number;
  String status = 'active';
  final services = <String>[];
  final route = <_Step>[];
  VitalSigns? vitals;
  AssessmentRecord? assessment;
  ConsultationRecord? consultation;
  bool? medicineGiven;
}

class _Step {
  _Step(this.id, this.stationId, this.order, this.status);

  final int id;
  final String stationId;
  final int order;
  String status;
  String? reason;
}
