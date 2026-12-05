import '../../../data/repositories/admin_repository.dart';

/// What a station that is not active does to the routes: a new visit's queue is made from active stations
/// only, so its patients pass straight from the step before it to the step after (the database does this when
/// it builds the queue). Stations and Services and routes both say so, from these.

/// The stations a new patient of [serviceId] passes, in step order, like "Vital signs, then Pharmacy": the
/// route's steps whose station is ticked Active in [stations], leaving out [without] as well.
String walkedPath(Object? serviceId, {required List<DbRow> steps, required List<DbRow> stations, Object? without}) {
  bool active(Object? id) => id != without && stations.any((s) => s['station_id'] == id && s['is_active'] == true);
  String name(Object? id) => '${stations.where((s) => s['station_id'] == id).firstOrNull?['name'] ?? id}';
  final route = steps.where((r) => r['service_id'] == serviceId).toList()
    ..sort((a, b) => (a['step_order'] as num).compareTo(b['step_order'] as num));
  final left = [
    for (final r in route)
      if (active(r['station_id'])) name(r['station_id']),
  ];
  return left.isEmpty ? 'no station left' : left.join(', then ');
}

/// The active services whose route has [stationId] as a step, each with the path a new patient would walk
/// without it, like "General consultation (Vital signs, then Pharmacy)".
List<String> routesWithout(
  Object? stationId, {
  required List<DbRow> services,
  required List<DbRow> steps,
  required List<DbRow> stations,
}) => [
  for (final service in services.where((s) => s['is_active'] == true))
    if (steps.any((r) => r['service_id'] == service['service_id'] && r['station_id'] == stationId))
      '${service['name']} (${walkedPath(service['service_id'], steps: steps, stations: stations, without: stationId)})',
];

/// The question on Stations before a station in use is switched off. Null when nothing changes for patients:
/// the station stays active, was already off, is new, or no active service passes it.
Future<String?> stationOffWarning(AdminSource source, DbRow values) async {
  if (values['is_active'] != false) return null;
  final id = values['station_id'];
  final stations = await source.rows('stations');
  if (stations.where((s) => s['station_id'] == id).firstOrNull?['is_active'] != true) return null;
  final routes = routesWithout(
    id,
    services: await source.rows('services'),
    steps: await source.rows('service_stations'),
    stations: stations,
  );
  if (routes.isEmpty) return null;
  final name = '${values['name']}';
  final doctor = values['station_kind'] == 'consultation'
      ? ' These patients will not see a doctor or nurse for consultation.'
      : '';
  return 'Patients who start a visit from now on skip $name. Their queue goes: ${routes.join('; ')}.$doctor '
      'It cannot be switched off while patients in line today still have to pass it. The routes on Services and '
      'routes keep $name as a step, marked as skipped, so ticking Active again brings it back.';
}
