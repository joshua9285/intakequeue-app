import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/widgets/account_created.dart';
import '../core/i18n/language.dart';
import '../core/widgets/idle_guard.dart';
import '../data/repositories/connection_watch.dart';
import '../data/repositories/desk_source.dart';
import '../data/repositories/help_source.dart';
import '../data/repositories/sample_help_source.dart';
import '../data/repositories/my_queue_repository.dart';
import '../data/repositories/queue_fix_source.dart';
import '../data/repositories/admin_repository.dart';
import '../data/repositories/patient_portal_repository.dart';
import '../data/repositories/password_reset_source.dart';
import '../data/repositories/sample_admin_source.dart';
import '../data/repositories/sample_password_reset_source.dart';
import '../data/repositories/sample_patient_portal_source.dart';
import '../data/repositories/sample_desk_source.dart';
import '../data/repositories/sample_my_queue_source.dart';
import '../data/repositories/sample_queue_fix_source.dart';
import '../features/display/display_board.dart';
import '../data/repositories/reports_source.dart';
import '../data/repositories/sample_reports_source.dart';
import '../data/repositories/sample_service_record_source.dart';
import '../data/repositories/sample_station_queue_source.dart';
import '../data/repositories/service_record_source.dart';
import '../data/repositories/own_password_source.dart';
import '../data/repositories/station_queue_source.dart';
import '../features/display/sample_display_source.dart';
import 'router.dart';
import 'session.dart';
import 'text_size.dart';
import 'theme.dart';
import 'theme_mode.dart';

/// The whole app: one Flutter web build serving the patient site, staff site,
/// public display, reports and admin, separated by URL and guarded by role.
class IntakeQueueApp extends StatefulWidget {
  const IntakeQueueApp({
    super.key,
    required this.session,
    this.theme,
    this.textSize,
    this.language,
    this.display = const SampleDisplaySource(),
    this.myQueue = const SampleMyQueueSource(),
    this.portal,
    this.admin,
    this.passwordReset,
    this.queue,
    this.desk,
    this.fixes,
    this.records,
    this.ownPassword,
    this.reports,
    this.connection,
    this.help,
  });

  final SessionController session;

  /// The saved light or dark choice. Follows the device when not given.
  final ThemeController? theme;

  /// The saved text size. Normal when not given.
  final TextSizeController? textSize;

  /// The saved English or Filipino choice. English when not given.
  final LanguageController? language;

  /// Data for the public display. Sample numbers until the live source is connected (roadmap J10).
  final DisplaySource display;

  /// Data for the patient's My queue page. Made-up numbers unless the real source is given (main.dart).
  final MyQueueSource myQueue;

  /// Data for the patient's Home, Book, My appointments, Family and Account pages. Made-up unless given (main.dart).
  final PatientPortalSource? portal;

  /// Data for the admin pages. Made-up data when not given (tests, previews).
  final AdminSource? admin;

  /// Forgot password and the reset page. Made-up (nothing is sent) when not given.
  final PasswordResetSource? passwordReset;

  /// Data for the staff station queue. Made-up numbers when not given (tests, previews).
  final StationQueueSource? queue;

  /// Data for the front desk tabs (Front desk, Check in, Walk-in, Close the day, Outage log). Made-up when not given.
  final DeskSource? desk;

  /// Data for Exceptions and Corrections. Made-up when not given.
  final QueueFixSource? fixes;

  /// Data for Serving a patient (each station's record). Made-up when not given.
  final ServiceRecordSource? records;

  /// Set your password (first login with a temporary password). Made-up when not given.
  final OwnPasswordSource? ownPassword;

  /// Data for the reports. Made-up numbers when not given (tests, previews).
  final ReportsSource? reports;

  /// Opening hours and services for the Help page. Made-up when not given.
  final HelpSource? help;

  /// Watches the server for the staff pages' offline banner (paper log). None in tests and previews.
  final ConnectionWatch? connection;

  @override
  State<IntakeQueueApp> createState() => _IntakeQueueAppState();
}

class _IntakeQueueAppState extends State<IntakeQueueApp> {
  late final ThemeController _theme = widget.theme ?? ThemeController();
  late final TextSizeController _textSize = widget.textSize ?? TextSizeController();
  late final LanguageController _language = widget.language ?? LanguageController();
  late final GoRouter _router = buildRouter(
    widget.session,
    display: widget.display,
    myQueue: widget.myQueue,
    portal: widget.portal ?? SamplePatientPortalSource(),
    queue: widget.queue ?? SampleStationQueueSource(),
    desk: widget.desk ?? SampleDeskSource(),
    fixes: widget.fixes ?? SampleQueueFixSource(),
    records: widget.records ?? SampleServiceRecordSource(),
    ownPassword: widget.ownPassword ?? SampleOwnPasswordSource(),
    reports: widget.reports ?? const SampleReportsSource(),
    admin: widget.admin ?? SampleAdminSource(),
    passwordReset: widget.passwordReset ?? SamplePasswordResetSource(),
    help: widget.help ?? const SampleHelpSource(),
  );

  bool _popupOpen = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_showAccountCreated);
    widget.session.addListener(_staffInEnglish);
    _staffInEnglish();
    _showAccountCreated();
  }

  /// The staff and admin pages are English only (the language choice is for patients and the public pages).
  void _staffInEnglish() {
    final kind = widget.session.snapshot.kind;
    LanguageController.staffSignedIn = kind == UserKind.staff || kind == UserKind.inactiveStaff;
  }

  /// Shows the "Account created" popup once, after the router has opened the right page.
  void _showAccountCreated() {
    if (_popupOpen || !widget.session.accountCreated) return;
    _popupOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final context = _router.routerDelegate.navigatorKey.currentContext;
      final seen = context != null && context.mounted && await showAccountCreated(context, widget.session.snapshot);
      _popupOpen = false;
      if (!mounted) return;
      // A page change can take the popup away before it is read: then it is shown again.
      seen ? await widget.session.accountCreatedSeen() : _showAccountCreated();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    widget.session.removeListener(_showAccountCreated);
    widget.session.removeListener(_staffInEnglish);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = SessionScope(
      session: widget.session,
      child: LanguageScope(
        controller: _language,
        child: TextSizeScope(
          controller: _textSize,
          child: ThemeScope(
            controller: _theme,
            child: ValueListenableBuilder(
              valueListenable: _theme,
              builder: (context, mode, _) => MaterialApp.router(
                title: AppText.appName,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: mode,
                routerConfig: _router,
                builder: (context, child) => TextSizeApplied(
                  child: IdleGuard(session: widget.session, child: child ?? const SizedBox()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final connection = widget.connection;
    return connection == null ? app : ConnectionScope(watch: connection, child: app);
  }
}
