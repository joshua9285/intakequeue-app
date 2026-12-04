import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/session.dart';
import 'app/text_size.dart';
import 'app/theme_mode.dart';
import 'core/i18n/language.dart';
import 'core/page_ready.dart';
import 'config/supabase_config.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/connection_watch.dart';
import 'data/repositories/desk_repository.dart';
import 'data/repositories/help_source.dart';
import 'data/repositories/display_repository.dart';
import 'data/repositories/my_queue_repository.dart';
import 'data/repositories/admin_repository.dart';
import 'data/repositories/password_reset_source.dart';
import 'data/repositories/patient_portal_repository.dart';
import 'data/repositories/queue_fix_repository.dart';
import 'data/repositories/reports_repository.dart';
import 'data/repositories/own_password_source.dart';
import 'data/repositories/service_record_repository.dart';
import 'data/repositories/station_queue_repository.dart';

/// Start: connect to Supabase, restore the saved login, then show the app.
/// Run with: flutter run -d chrome
/// (add --dart-define-from-file=env.json only to point at another Supabase project).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.publishableKey);
  final session = SupabaseSessionController(AuthRepository(Supabase.instance.client));
  await session.start();
  final client = Supabase.instance.client;
  // One small read a minute; the staff pages say "switch to paper" after 5 minutes without an answer.
  final connection = ConnectionWatch(ping: () => client.from('stations').select('station_id').limit(1))..start();
  runApp(
    IntakeQueueApp(
      session: session,
      theme: await ThemeController.load(),
      textSize: await TextSizeController.load(),
      language: await LanguageController.load(),
      display: SupabaseDisplaySource(client),
      myQueue: SupabaseMyQueueSource(Supabase.instance.client),
      portal: SupabasePatientPortalSource(Supabase.instance.client),
      queue: SupabaseStationQueueSource(Supabase.instance.client),
      desk: SupabaseDeskSource(client),
      fixes: SupabaseQueueFixSource(client),
      records: SupabaseServiceRecordSource(client),
      ownPassword: SupabaseOwnPasswordSource(client),
      reports: SupabaseReportsSource(Supabase.instance.client),
      connection: connection,
      admin: SupabaseAdminSource(Supabase.instance.client),
      passwordReset: SupabasePasswordResetSource(client),
      help: SupabaseHelpSource(client),
    ),
  );
  // The loading screen in web/index.html stays until the first screen is drawn.
  WidgetsBinding.instance.addPostFrameCallback((_) => pageReady());
}
