import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n/language.dart';
import '../core/widgets/confirm_log_out.dart';
import '../core/widgets/language_bar.dart';
import '../core/widgets/message_page.dart';
import '../core/widgets/public_bar.dart';
import '../data/repositories/admin_repository.dart';
import '../features/admin/audit_log/audit_log_screen.dart';
import '../features/admin/data_requests/data_requests_screen.dart';
import '../features/admin/duplicates/duplicates_screen.dart';
import '../features/admin/home/admin_home_screen.dart';
import '../features/admin/lists/lists_screen.dart';
import '../features/admin/patients/patient_records_screen.dart';
import '../features/admin/schedules/schedules_screen.dart';
import '../features/admin/services/services_screen.dart';
import '../features/admin/settings/settings_screen.dart';
import '../features/admin/simulated_data/simulated_data_screen.dart';
import '../features/admin/staff_accounts/staff_accounts_screen.dart';
import '../features/admin/stations/stations_screen.dart';
import '../data/repositories/desk_source.dart';
import '../data/repositories/help_source.dart';
import '../data/repositories/sample_help_source.dart';
import '../data/repositories/my_queue_repository.dart';
import '../data/repositories/queue_fix_source.dart';
import '../data/repositories/patient_portal_repository.dart';
import '../features/display/display_board.dart';
import '../features/display/board_display_screen.dart';
import '../features/display/station_display_screen.dart';
import '../features/patient/appointments/appointments_screen.dart';
import '../features/patient/auth/forgot_password_screen.dart';
import '../features/patient/auth/login_screen.dart';
import '../features/patient/auth/patient_setup_screen.dart';
import '../features/patient/auth/register_screen.dart';
import '../features/patient/auth/reset_password_screen.dart';
import '../data/repositories/password_reset_source.dart';
import '../features/patient/booking/book_appointment_screen.dart';
import '../features/patient/dashboard/patient_dashboard_screen.dart';
import '../features/patient/family/family_member_screen.dart';
import '../features/patient/family/family_screen.dart';
import '../features/patient/help/help_screen.dart';
import '../features/patient/landing/landing_screen.dart';
import '../features/patient/privacy/privacy_requests_screen.dart';
import '../features/patient/profile/profile_screen.dart';
import '../features/patient/queue_status/queue_status_screen.dart';
import '../features/patient/visits/past_visits_screen.dart';
import '../features/prediction/prediction_screen.dart';
import '../features/reports/barangay_map/barangay_map_screen.dart';
import '../features/reports/dashboard/dashboard_screen.dart';
import '../features/reports/diagnoses/diagnoses_screen.dart';
import '../features/reports/privacy/privacy_summary_screen.dart';
import '../features/staff/auth/change_password_screen.dart';
import '../features/staff/auth/staff_login_screen.dart';
import '../features/staff/auth/staff_register_screen.dart';
import '../features/staff/corrections/corrections_screen.dart';
import '../features/staff/desk/check_in_screen.dart';
import '../features/staff/desk/close_day_screen.dart';
import '../features/staff/desk/desk_screen.dart';
import '../features/staff/exceptions/exceptions_screen.dart';
import '../features/staff/outage/outage_screen.dart';
import '../data/repositories/reports_source.dart';
import '../data/repositories/own_password_source.dart';
import '../data/repositories/service_record_source.dart';
import '../data/repositories/station_queue_source.dart';
import '../features/staff/queue/station_queue_screen.dart';
import '../features/staff/service/service_screen.dart';
import '../features/staff/walk_in/walk_in_screen.dart';
import 'role_guard.dart';
import 'routes.dart';
import 'session.dart';
import 'shells/patient_shell.dart';
import 'shells/staff_shell.dart';
import 'theme.dart';

/// Builds the app's router. Every navigation passes through [guardRedirect] (role_guard.dart),
/// and the router re-checks whenever the session changes (log in, log out, role change).
/// [display] feeds the public queue display; [myQueue] feeds the patient's My queue page;
/// [portal] feeds the other patient pages (Home, Book, My appointments, Family, Account);
/// [queue] feeds the staff station queue; [desk] feeds the front desk tabs; [fixes] feeds Exceptions and Corrections;
/// [records] feeds Serving a patient (each station's record); [ownPassword] feeds Set your password;
/// [reports] feeds the dashboard, the barangay map and the possible trends;
/// [admin] feeds the admin pages; [passwordReset] feeds forgot password and the reset page; [help] feeds the Help page.
GoRouter buildRouter(
  SessionController session, {
  required DisplaySource display,
  required MyQueueSource myQueue,
  required PatientPortalSource portal,
  required StationQueueSource queue,
  required DeskSource desk,
  required QueueFixSource fixes,
  required ServiceRecordSource records,
  required OwnPasswordSource ownPassword,
  required ReportsSource reports,
  required AdminSource admin,
  required PasswordResetSource passwordReset,
  HelpSource help = const SampleHelpSource(),
}) {
  GoRoute page(String path, Widget Function(GoRouterState s) build) =>
      GoRoute(path: path, builder: (context, state) => build(state));

  return GoRouter(
    initialLocation: Routes.landing,
    refreshListenable: session,
    redirect: (context, state) => guardRedirect(state.uri, session.snapshot, accountCreated: session.accountCreated),
    errorBuilder: (context, state) => const MessagePage(
      icon: Icons.search_off,
      title: 'Page not found',
      message: 'This address does not exist in IntakeQueue.',
      actionLabel: 'Go to home',
    ),
    routes: [
      // ---------------------------------------------------------- public
      page(Routes.landing, (_) => LandingScreen(display: display, hours: help)),
      page(Routes.help, (_) => _Plain(bar: true, child: HelpScreen(source: help))),
      page(Routes.login, (_) => const LoginScreen()),
      page(Routes.register, (_) => const RegisterScreen()),
      page(Routes.forgotPassword, (_) => ForgotPasswordScreen(source: passwordReset)),
      page(Routes.resetPassword, (_) => ResetPasswordScreen(source: passwordReset)),
      page(Routes.staffLogin, (_) => const EnglishOnly(child: StaffLoginScreen())),
      page(Routes.staffRegister, (_) => const EnglishOnly(child: StaffRegisterScreen())),
      page(Routes.patientSetup, (_) => const PatientSetupScreen()),
      // Public display: dark theme, no login. All stations, or one station per TV.
      GoRoute(
        path: Routes.display,
        // Dark on the waiting-area TV, light when the person picks light mode. The Builder makes the page
        // follow the sun/moon button at once.
        builder: (context, state) => Builder(
          builder: (context) => Theme(
            data: AppTheme.displayFor(Theme.of(context).brightness),
            // On a TV the board fills the screen; on a phone the site's bar stays.
            child: _Plain(
              bar: !BoardDisplayScreen.fullScreen(context),
              logIn: false,
              onDisplay: true,
              child: BoardDisplayScreen(source: display),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '${Routes.display}/:stationId',
        builder: (context, state) => Builder(
          builder: (context) => Theme(
            data: AppTheme.displayFor(Theme.of(context).brightness),
            child: _Plain(
              child: StationDisplayScreen(stationId: state.pathParameters['stationId']!, source: display),
            ),
          ),
        ),
      ),
      page(
        Routes.forbidden,
        (_) => const MessagePage(
          icon: Icons.lock_outline,
          title: 'Not available for your account',
          message: 'Your account role cannot open this page. Ask the RHU admin if you need access.',
          actionLabel: 'Go to my home',
        ),
      ),
      GoRoute(
        path: Routes.accountDisabled,
        builder: (context, state) => MessagePage(
          icon: Icons.person_off_outlined,
          title: 'Account not active',
          message: 'This staff account is waiting for admin approval, was not approved, or was deactivated. Ask the RHU admin.',
          actionLabel: 'Log out',
          onAction: () => confirmLogOut(context),
        ),
      ),

      // ---------------------------------------------------------- patient site (Jane)
      ShellRoute(
        builder: (context, state, child) =>
            PatientShell(location: state.uri.path, workingOnPaper: portal.workingOnPaper, child: child),
        routes: [
          page(Routes.patient, (_) => PatientDashboardScreen(portal: portal, myQueue: myQueue)),
          page(Routes.patientBook, (_) => BookAppointmentScreen(source: portal)),
          page(Routes.patientAppointments, (_) => AppointmentsScreen(source: portal)),
          page(Routes.patientQueue, (_) => QueueStatusScreen(source: myQueue)),
          page(Routes.patientFamily, (_) => FamilyScreen(source: portal)),
          page(Routes.patientFamilyNew, (_) => FamilyMemberScreen(source: portal)),
          page(
            '/patient/family/:patientId',
            (s) => FamilyMemberScreen(source: portal, patientId: int.tryParse(s.pathParameters['patientId']!)),
          ),
          page(Routes.patientProfile, (_) => ProfileScreen(source: portal)),
          page(Routes.patientVisits, (_) => PastVisitsScreen(source: portal)),
          page(Routes.patientPrivacy, (_) => PrivacyRequestsScreen(source: portal)),
        ],
      ),

      // ---------------------------------------------------------- staff, reports, admin
      page(Routes.staffChangePassword, (_) => _Plain(child: ChangePasswordScreen(source: ownPassword))),
      ShellRoute(
        builder: (context, state, child) => StaffShell(location: state.uri.path, admin: admin, child: child),
        routes: [
          // Mark Joshua: desk and stations
          // "Station queues" opens the station queue, which has every station one tap away.
          page(Routes.staff, (_) => StationQueueScreen(source: queue)),
          page(Routes.desk, (_) => DeskScreen(source: desk)),
          page(Routes.deskCheckIn, (s) => CheckInScreen(source: desk, reference: s.uri.queryParameters['ref'])),
          page(
            Routes.deskWalkIn,
            (s) => WalkInScreen(source: desk, patientId: int.tryParse(s.uri.queryParameters['patient'] ?? '')),
          ),
          page(Routes.deskCloseDay, (_) => CloseDayScreen(source: desk)),
          page(
            '/staff/station/:stationId',
            (s) => StationQueueScreen(source: queue, stationId: s.pathParameters['stationId']),
          ),
          page(
            '/staff/station/:stationId/visit/:visitId',
            (s) => ServiceScreen(
              source: records,
              stationId: s.pathParameters['stationId']!,
              visitId: s.pathParameters['visitId']!,
            ),
          ),
          page(Routes.exceptions, (_) => ExceptionsScreen(fixes: fixes, desk: desk, stations: queue)),
          page(Routes.corrections, (_) => CorrectionsScreen(fixes: fixes)),
          page(Routes.outage, (_) => OutageScreen(source: desk)),

          // Daniel: reports, map, prediction
          page(Routes.reports, (_) => DashboardScreen(source: reports)),
          page(Routes.reportsMap, (_) => BarangayMapScreen(source: reports)),
          page(Routes.reportsPrediction, (_) => PredictionScreen(source: reports)),
          page(Routes.reportsDiagnoses, (_) => DiagnosesScreen(source: reports)),
          page(Routes.reportsPrivacy, (_) => const PrivacySummaryScreen()),

          // Jane: admin
          page(Routes.admin, (_) => AdminHomeScreen(source: admin)),
          page(Routes.adminStaff, (_) => StaffAccountsScreen(source: admin)),
          page(Routes.adminServices, (_) => ServicesScreen(source: admin)),
          page(Routes.adminStations, (_) => StationsScreen(source: admin)),
          page(Routes.adminSchedules, (_) => SchedulesScreen(source: admin)),
          page(Routes.adminLists, (_) => ListsScreen(source: admin)),
          page(Routes.adminSettings, (_) => SettingsScreen(source: admin)),
          // ?no=P-000123 opens that patient; &from=/admin/duplicates adds Back to the page that linked here.
          page(
            Routes.adminPatients,
            (s) => PatientRecordsScreen(
              source: admin,
              patientNo: s.uri.queryParameters['no'],
              backTo: s.uri.queryParameters['from'],
            ),
          ),
          page(Routes.adminDuplicates, (_) => DuplicatesScreen(source: admin)),
          page(Routes.adminDataRequests, (_) => DataRequestsScreen(source: admin)),
          page(Routes.adminSimulatedData, (_) => SimulatedDataScreen(source: admin)),
          // ?no=P-000123 shows the entries of that patient, from Patient records.
          page(Routes.adminAuditLog, (s) => AuditLogScreen(source: admin, patientNo: s.uri.queryParameters['no'])),
        ],
      ),
    ],
  );
}

/// A bare page (no menu) for screens that are not inside a section frame.
class _Plain extends StatelessWidget {
  const _Plain({required this.child, this.bar = false, this.logIn = true, this.onDisplay = false});
  final Widget child;

  /// The waiting-area TV has no bar.
  final bool bar;
  final bool logIn;

  /// The page is the queue display, so the bar does not link to it.
  final bool onDisplay;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: bar ? PublicBar(logIn: logIn, onDisplay: onDisplay) : null,
    body: SafeArea(
      child: bar
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [const LanguageBar(), Expanded(child: child)],
            )
          : child,
    ),
  );
}
