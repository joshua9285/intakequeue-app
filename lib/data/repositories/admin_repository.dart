import 'package:supabase_flutter/supabase_flutter.dart';

/// One database row as the admin screens handle it: column name -> value.
typedef DbRow = Map<String, dynamic>;

/// Raised with a message the admin can read, never a raw database error.
class AdminException implements Exception {
  const AdminException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What the admin screens (Fig. 16, 17) read and write. Owner: Jane Arianne A. Gaela.
///
/// The configuration tables (services, stations, schedules, lists, settings) are edited
/// directly: Row Level Security lets only the `admin` role insert, update or delete them.
/// [SampleAdminSource] keeps the same data in memory for tests and previews.
abstract class AdminSource {
  /// True when the data is made up (tests, previews); screens then say "Sample data".
  bool get isSample;

  /// The signed-in admin's id, written as "reviewed by" on decisions.
  String? get userId;

  /// Rows of [table], ordered by the given columns. Optional narrowing:
  /// [equals] keeps rows whose columns have those values, [oneOf] keeps rows whose column is in a list,
  /// [search] keeps rows where each typed word is in at least one of the columns, so "Juan Cruz" finds a first
  /// name Juan with a last name Cruz; [limit] caps the number of rows.
  /// [between] keeps rows whose column is from the first value (included) up to the second (left out);
  /// either end may be null for an open range, e.g. audit entries from one date to another.
  Future<List<DbRow>> rows(
    String table, {
    List<String> orderBy = const [],
    bool descending = false,
    int? limit,
    DbRow equals = const {},
    (String, List<Object>)? oneOf,
    (List<String>, String)? search,
    (String, Object?, Object?)? between,
  });

  /// Calls a `public` database function, such as `complete_privacy_request`.
  Future<void> rpc(String name, DbRow params);

  Future<void> insert(String table, DbRow values);

  /// Inserts one row and returns it as stored (with its new id).
  Future<DbRow> insertReturning(String table, DbRow values);

  /// Inserts many rows, in batches.
  Future<void> insertAll(String table, List<DbRow> values);

  /// Updates the row that matches every column in [key].
  Future<void> update(String table, DbRow key, DbRow values);

  Future<void> delete(String table, DbRow key);

  /// A new temporary password for the patient account of [patientId], for a patient who forgot theirs and has no
  /// email to reset it with. Made by the `patient-password` Edge Function, which checks the caller is front desk
  /// or admin and writes the audit log. Returned once, to be told to the patient in person.
  Future<String> temporaryPassword(int patientId);
}

/// The real source: Supabase tables under admin-only RLS.
class SupabaseAdminSource implements AdminSource {
  SupabaseAdminSource(this._client);
  final SupabaseClient _client;

  @override
  bool get isSample => false;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<List<DbRow>> rows(
    String table, {
    List<String> orderBy = const [],
    bool descending = false,
    int? limit,
    DbRow equals = const {},
    (String, List<Object>)? oneOf,
    (List<String>, String)? search,
    (String, Object?, Object?)? between,
  }) => _run(reading: true, () async {
    var filter = _client.from(table).select();
    for (final e in equals.entries) {
      filter = filter.eq(e.key, e.value as Object);
    }
    if (between != null) {
      final (column, from, to) = between;
      if (from != null) filter = filter.gte(column, from);
      if (to != null) filter = filter.lt(column, to);
    }
    if (oneOf != null) filter = filter.inFilter(oneOf.$1, oneOf.$2);
    if (search != null) {
      final words = searchWords(search.$2);
      // One "or" per word, all of them required: every word must be in some column.
      String anyColumn(String w) => [for (final c in search.$1) '$c.ilike.%$w%'].join(',');
      if (words.length == 1) filter = filter.or(anyColumn(words.single));
      if (words.length > 1) filter = filter.or('and(${[for (final w in words) 'or(${anyColumn(w)})'].join(',')})');
    }
    PostgrestTransformBuilder<PostgrestList> ordered = filter;
    for (final c in orderBy) {
      ordered = ordered.order(c, ascending: !descending);
    }
    if (limit != null) ordered = ordered.limit(limit);
    final list = await ordered;
    return [for (final r in list) DbRow.from(r)];
  });

  @override
  Future<void> rpc(String name, DbRow params) => _run(() => _client.rpc(name, params: params));

  @override
  Future<void> insert(String table, DbRow values) => _run(() => _client.from(table).insert(values));

  @override
  Future<DbRow> insertReturning(String table, DbRow values) =>
      _run(() async => DbRow.from(await _client.from(table).insert(values).select().single()));

  @override
  Future<void> insertAll(String table, List<DbRow> values) => _run(() async {
    for (var i = 0; i < values.length; i += 500) {
      await _client.from(table).insert(values.sublist(i, i + 500 > values.length ? values.length : i + 500));
    }
  });

  @override
  Future<void> update(String table, DbRow key, DbRow values) => _run(() async {
    var query = _client.from(table).update(values);
    for (final e in key.entries) {
      query = query.eq(e.key, e.value as Object);
    }
    // select() makes a row that RLS hid show up as an error instead of "saved".
    final changed = await query.select();
    if (changed.isEmpty) {
      throw const AdminException(
        'Not saved: this record was not found. Someone may have changed or removed it. Reload the page to see it now.',
      );
    }
  });

  @override
  Future<void> delete(String table, DbRow key) => _run(() async {
    var query = _client.from(table).delete();
    for (final e in key.entries) {
      query = query.eq(e.key, e.value as Object);
    }
    // As with update: a row that RLS hid, or that is already gone, is an error, not "deleted".
    final removed = await query.select();
    if (removed.isEmpty) throw const AdminException('Nothing was deleted. Reload the page; it may be gone already.');
  });

  @override
  Future<String> temporaryPassword(int patientId) async {
    try {
      final response = await _client.functions.invoke('patient-password', body: {'patient_id': patientId});
      return (response.data as Map)['temporary_password'] as String;
    } on FunctionException catch (e) {
      final code = e.details is Map ? (e.details as Map)['error'] : null;
      throw AdminException(switch (code) {
        'no_account' => 'This patient has no account of their own to log in with.',
        'not_allowed' || 'not_logged_in' => 'Only front desk staff and admins can give a temporary password.',
        _ => 'A temporary password could not be made right now. Please try again.',
      });
    } catch (_) {
      throw const AdminException(
        'A temporary password could not be made. Check your internet connection and try again.',
      );
    }
  }

  /// Runs one database call and turns any failure into plain words. [reading] picks the wording:
  /// opening a page that fails must not say a change was not saved.
  Future<T> _run<T>(Future<T> Function() action, {bool reading = false}) async {
    try {
      return await action();
    } on AdminException {
      rethrow;
    } on PostgrestException catch (e) {
      throw AdminException(reading ? _explainRead(e) : explainWrite(e.code, e.message));
    } catch (_) {
      throw AdminException(
        reading
            ? 'This could not be loaded. Check your internet connection and try again.'
            : 'The change could not be saved. Check your internet connection and try again.',
      );
    }
  }

  String _explainRead(PostgrestException e) => switch (e.code) {
    '42501' => 'This account is not allowed to see this. Only an admin can.',
    _ => 'This could not be loaded. Please try again.',
  };
}

/// Plain words for the save errors an admin can actually cause, from the Postgres error [code] and [message].
/// A rule the database names (a unique or check constraint) gets its own sentence; a sentence the database
/// raises on purpose, like "That time slot is full", is shown as it is.
String explainWrite(String? code, String message) {
  final rule = RegExp(r'constraint "([^"]+)"').firstMatch(message)?.group(1) ?? '';
  for (final (part, words) in _ruleWords) {
    if (rule.contains(part)) return words;
  }
  return switch (code) {
    '23505' => 'That code or name is already used. Choose a different one.',
    '23503' => 'It is still used by other records. Deactivate it instead of deleting it.',
    // A named check the list above does not know: general words.
    '23514' when rule.isNotEmpty => 'One of the values is not allowed. Check the numbers, dates and times.',
    // The database's own sentences, e.g. "That time slot is full" or "This record is already linked".
    '23514' || 'P0001' => message,
    '42501' => 'This account is not allowed to change that. Only an admin can.',
    _ => 'The change could not be saved. Please try again.',
  };
}

/// The words of a search, without the characters that mean something inside a PostgREST filter.
List<String> searchWords(String text) =>
    text.replaceAll(RegExp(r'[%,()*.:]'), ' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

/// Postgres names unnamed rules after the table and columns, e.g. "service_stations_service_id_step_order_key",
/// and table-wide checks "<table>_check", "<table>_check1" in the order the migration lists them
/// (checked against the hosted database). Longer names come first, since the match is by containment.
/// The forms check most of these first; these sentences are for what slips past (another admin saving at once).
const _ruleWords = [
  ('service_stations_service_id_step_order', 'This service already has a step with that number.'),
  ('services_queue_prefix', 'That queue letter is already used by another service. Choose a different one.'),
  ('patients_contact_format', 'Use a mobile number like 09171234567, or a landline with its area code.'),
  (
    'patients_required_fields',
    'First name, last name, sex, birthdate, barangay and contact number cannot be left empty.',
  ),
  ('appointments_slot_id', 'It has bookings, so it cannot be deleted. Edit it and untick Active instead.'),
  ('schedule_slots_schedule_id_starts_at', 'This schedule already has a slot starting at that time.'),
  ('calendar_exceptions_exception_date_service_id', 'There is already a holiday or closure on that date for it.'),
  ('services_check', 'The maximum age cannot be below the minimum age.'),
  ('service_schedules_check1', 'Effective until cannot be before Effective from.'),
  ('service_schedules_check', 'Ends at must be after Starts at.'),
  ('schedule_slots_check', 'Ends at must be after Starts at.'),
  ('rhu_hours_check1', 'Lunch needs both a start and an end, and must end after it starts.'),
  ('rhu_hours_check', 'An open day needs Opens and Closes, and must close after it opens.'),
  ('calendar_exceptions_check1', 'Special hours need Opens and Closes, and must close after they open.'),
  ('calendar_exceptions_check', 'Service suspended needs the service it applies to.'),
];
