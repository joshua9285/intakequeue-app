import 'package:supabase_flutter/supabase_flutter.dart';

/// A barangay to choose from (`ref_barangay`).
typedef Barangay = ({String code, String name, bool isOutside});

/// The account holder's own record and consent (Fig. 2).
class PatientRepository {
  PatientRepository(this._client);

  final SupabaseClient _client;

  Future<List<Barangay>> barangays() async {
    final rows = await _client
        .from('ref_barangay')
        .select('psgc10, barangay_name, rhu_label, is_outside_luisiana')
        .eq('is_active', true)
        .order('sort_order', ascending: true);
    return [
      for (final r in rows)
        (
          code: r['psgc10'] as String,
          name: (r['rhu_label'] ?? r['barangay_name']) as String,
          isOutside: r['is_outside_luisiana'] as bool,
        ),
    ];
  }

  /// True when a patient with this name and birthdate is already registered (GUI Fig. 25). Only yes or no comes back,
  /// never who. The database still decides nothing: an admin reviews the possible duplicate later.
  Future<bool> possibleExistingRecord({
    required String firstName,
    required String lastName,
    required String birthdate,
  }) async {
    final found = await _client.rpc(
      'possible_existing_record',
      params: {'p_first_name': firstName, 'p_last_name': lastName, 'p_birthdate': birthdate},
    );
    return found == true;
  }

  /// Saves the basic information, then the privacy consent. Safe to try again when the second step failed.
  Future<void> saveOwnRecord(
    Map<String, dynamic> details, {
    required String consentBy,
    required bool isGuardian,
  }) async {
    final userId = _client.auth.currentUser!.id;
    final existing = await _client
        .from('patients')
        .select('id')
        .eq('account_user_id', userId)
        .eq('relationship_to_holder', 'self')
        .limit(1);
    final int id;
    if (existing.isNotEmpty) {
      id = existing.first['id'] as int;
    } else {
      final row = await _client
          .from('patients')
          .insert({...details, 'account_user_id': userId, 'relationship_to_holder': 'self'})
          .select('id')
          .single();
      id = row['id'] as int;
    }
    await grantPrivacyConsent(_client, id, consentBy: consentBy, isGuardian: isGuardian);
  }
}

/// Records the data privacy consent for [patientId] (the patient, or the guardian for a minor).
/// Kept outside the class so the screens' test fakes of PatientRepository stay valid.
Future<void> grantPrivacyConsent(
  SupabaseClient client,
  int patientId, {
  required String consentBy,
  required bool isGuardian,
}) async {
  final notices = await client
      .from('consent_notices')
      .select('id')
      .eq('consent_type', 'data_privacy')
      .eq('language', 'en')
      .isFilter('effective_to', null)
      .order('effective_from', ascending: false)
      .limit(1);
  await client.from('patient_consents').insert({
    'patient_id': patientId,
    'notice_id': notices.isEmpty ? null : notices.first['id'],
    'consent_type': 'data_privacy',
    'is_granted': true,
    'granted_by_name': consentBy,
    'granted_by_relationship': isGuardian ? 'guardian' : 'self',
    'channel': 'online',
  });
}
