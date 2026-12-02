/// Supabase connection settings.
///
/// Both values ship to users and are safe to commit; row-level security is
/// what protects the data. Never put a secret or service_role key here.
/// Override with `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`.
abstract final class SupabaseConfig {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://iziadwqrzpoolkzxjuzs.supabase.co',
  );

  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable___mNt2oXvFYSfzNrohHK9Q_wzwW9XXv',
  );
}
