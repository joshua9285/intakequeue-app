/// Every URL of the app in one place. Use these instead of typing paths in screens.
///
/// Sections and owners (see lib/README.md):
///   public + patient site + display + admin -> Jane Arianne A. Gaela
///   staff (desk and stations)               -> Mark Joshua B. Cajayon
///   reports, map, prediction                -> Daniel Alexander M. Virtusio
class Routes {
  const Routes._();

  // Public (no login)
  static const landing = '/';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';

  /// Where the link in the reset email lands: choose a new password. Only open while recovering.
  static const resetPassword = '/reset-password';
  static const display = '/display';
  static String displayFor(String stationId) => '/display/$stationId';

  // Patient site (patient account)
  static const patient = '/patient';

  /// Basic information, asked once right after the account is made.
  static const patientSetup = '/patient/setup';
  static const patientBook = '/patient/book';
  static const patientAppointments = '/patient/appointments';
  static const patientQueue = '/patient/queue';
  static const patientFamily = '/patient/family';
  static const patientFamilyNew = '/patient/family/new';
  static String patientFamilyEdit(int patientId) => '/patient/family/$patientId';
  static const patientProfile = '/patient/profile';
  static const patientPrivacy = '/patient/privacy';
  static const patientVisits = '/patient/visits';

  // Staff site
  static const staffLogin = '/staff/login';
  static const staffRegister = '/staff/register';
  static const staffChangePassword = '/staff/change-password';
  static const staff = '/staff';
  static const desk = '/staff/desk';
  static const deskCheckIn = '/staff/desk/check-in';
  static const deskWalkIn = '/staff/desk/walk-in';
  static const deskCloseDay = '/staff/desk/close-day';
  static String station(String stationId) => '/staff/station/$stationId';
  static String stationVisit(String stationId, String visitId) => '/staff/station/$stationId/visit/$visitId';
  static const exceptions = '/staff/exceptions';
  static const corrections = '/staff/corrections';
  static const outage = '/staff/outage';

  // Reports, map and prediction (staff)
  static const reports = '/reports';
  static const reportsMap = '/reports/map';
  static const reportsPrediction = '/reports/prediction';
  static const reportsDiagnoses = '/reports/diagnoses';
  static const reportsPrivacy = '/reports/privacy';

  // Admin
  static const admin = '/admin';
  static const adminStaff = '/admin/staff';
  static const adminServices = '/admin/services';
  static const adminStations = '/admin/stations';
  static const adminSchedules = '/admin/schedules';
  static const adminLists = '/admin/lists';
  static const adminSettings = '/admin/settings';
  static const adminPatients = '/admin/patients';
  static const adminDuplicates = '/admin/duplicates';
  static const adminDataRequests = '/admin/data-requests';
  static const adminSimulatedData = '/admin/simulated-data';
  static const adminAuditLog = '/admin/audit-log';

  static const help = '/help';

  // Messages
  static const forbidden = '/forbidden';
  static const accountDisabled = '/account-disabled';
}
