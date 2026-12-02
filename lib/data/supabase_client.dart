import 'package:supabase_flutter/supabase_flutter.dart';

/// The one Supabase client of the app. Only code inside lib/data/ should use it;
/// screens call a repository instead (see lib/README.md).
SupabaseClient get supabase => Supabase.instance.client;
