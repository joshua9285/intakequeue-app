import 'package:material_ui/material_ui.dart';

import 'pages/admin_pages.dart';
import 'pages/front_desk_pages.dart';
import 'pages/patient_pages.dart';
import 'pages/public_pages.dart';
import 'pages/report_pages.dart';
import 'pages/station_pages.dart';
import 'theme.dart';

/// Every page and its address.
final Map<String, WidgetBuilder> routes = {
  // Public
  '/': (_) => const LandingPage(),
  '/login': (_) => const LoginChoicePage(),
  '/services': (_) => const ServicesPage(),
  '/privacy': (_) => const PrivacyNoticePage(),
  '/display': (_) => const DisplayPage(),
  '/new-password': (_) => const NewPasswordPage(),
  // Patient site
  '/patient/login': (_) => const LoginPage(staff: false),
  '/patient/register': (_) => const PatientRegisterPage(),
  '/patient/forgot': (_) => const ForgotPasswordPage(staff: false),
  '/patient': (_) => const PatientDashboardPage(),
  '/patient/book': (_) => const BookPage(),
  '/patient/appointments': (_) => const AppointmentsPage(),
  '/patient/queue': (_) => const MyQueuePage(),
  '/patient/visits': (_) => const PastVisitsPage(),
  '/patient/profile': (_) => const ProfilePage(),
  '/patient/family': (_) => const FamilyPage(),
  '/patient/family/new': (_) => const FamilyNewPage(),
  '/patient/family/edit': (_) => const FamilyEditPage(),
  '/patient/account': (_) => const PatientAccountPage(),
  '/patient/privacy': (_) => const PatientPrivacyPage(),
  // Staff entry
  '/staff/login': (_) => const LoginPage(staff: true),
  '/staff/register': (_) => const StaffRegisterPage(),
  '/staff/forgot': (_) => const ForgotPasswordPage(staff: true),
  '/staff/pending': (_) => const StaffStatusPage(
    title: 'Waiting for approval',
    message: 'The RHU administrator must approve your account before you can log in.',
  ),
  '/staff/denied': (_) => const StaffStatusPage(
    title: 'Access denied',
    message: 'This account is not authorized or was deactivated. Please contact the RHU administrator.',
  ),
  '/staff/change-password': (_) => const NewPasswordPage(forced: true),
  // Front desk
  '/staff': (_) => const StaffDashboardPage(),
  '/staff/checkin': (_) => const CheckInPage(),
  '/staff/walkin': (_) => const WalkInPage(),
  '/staff/book': (_) => const DeskBookPage(),
  '/staff/appointments': (_) => const StaffAppointmentsPage(),
  '/staff/visits': (_) => const VisitsPage(),
  '/staff/patients': (_) => const PatientsPage(),
  '/staff/patients/detail': (_) => const PatientDetailPage(),
  '/staff/emergency': (_) => const EmergencyPage(),
  '/staff/disruptions': (_) => const DisruptionsPage(),
  '/staff/outage': (_) => const OutagePage(),
  '/staff/close-day': (_) => const CloseDayPage(),
  // Health staff
  '/staff/station': (_) => const StationPage(),
  '/staff/corrections': (_) => const CorrectionsPage(),
  // Reports
  '/staff/reports': (_) => const ReportsPage(),
  '/staff/map': (_) => const MapPage(),
  '/staff/prediction': (_) => const PredictionPage(),
  // Admin
  '/admin/staff': (_) => const AdminStaffPage(),
  '/admin/services': (_) => const AdminServicesPage(),
  '/admin/stations': (_) => const AdminStationsPage(),
  '/admin/schedules': (_) => const AdminSchedulesPage(),
  '/admin/calendar': (_) => const AdminCalendarPage(),
  '/admin/purposes': (_) => const AdminPurposesPage(),
  '/admin/rules': (_) => const AdminRulesPage(),
  '/admin/lists': (_) => const AdminListsPage(),
  '/admin/notices': (_) => const AdminNoticesPage(),
  '/admin/duplicates': (_) => const AdminDuplicatesPage(),
  '/admin/privacy': (_) => const AdminPrivacyPage(),
  '/admin/simulated': (_) => const AdminSimulatedPage(),
  '/admin/audit': (_) => const AdminAuditPage(),
};

class PreviewApp extends StatelessWidget {
  const PreviewApp({super.key, this.initialRoute});
  final String? initialRoute;

  static Route<void> _route(RouteSettings settings) => PageRouteBuilder<void>(
    settings: settings,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, _, _) => (routes[settings.name] ?? (_) => const NotFoundPage())(context),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'IntakeQueue',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    initialRoute: initialRoute,
    onGenerateRoute: _route,
    // Opens only the typed address, not every parent page under it.
    onGenerateInitialRoutes: (name) => [_route(RouteSettings(name: name))],
  );
}
