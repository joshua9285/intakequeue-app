import '../data/models/staff_role.dart';
import 'routes.dart';
import 'session.dart';

/// Who may open a route.
enum Access {
  /// Anyone, logged in or not (landing page, public display).
  public,

  /// Only when NOT logged in (login and sign-up pages). Logged-in users go to their home.
  guestOnly,

  /// A patient account (patient site).
  patient,

  /// A staff account; [RouteRule.roles] narrows it further.
  staff,

  /// Only while a password-reset link is being used (the page that sets the new password).
  recovery,
}

class RouteRule {
  const RouteRule(this.prefix, this.access, [this.roles = const {}]);

  /// The rule applies to this path and everything under it.
  final String prefix;
  final Access access;

  /// For [Access.staff]: roles allowed. Empty means every staff role.
  final Set<StaffRole> roles;

  bool matches(String path) => path == prefix || (prefix != '/' && path.startsWith('$prefix/'));
}

const _admin = {StaffRole.admin};
const _deskTeam = {StaffRole.admin, StaffRole.desk};
const _clinical = {StaffRole.admin, StaffRole.healthWorker};

/// The access table. The most specific (longest) matching prefix wins.
/// Database RLS and functions enforce the same rules again; this only keeps people on the right pages.
const routeRules = <RouteRule>[
  RouteRule(Routes.landing, Access.public),
  RouteRule(Routes.display, Access.public),
  RouteRule(Routes.help, Access.public),
  RouteRule(Routes.forbidden, Access.public),
  RouteRule(Routes.accountDisabled, Access.public),
  RouteRule(Routes.login, Access.guestOnly),
  RouteRule(Routes.register, Access.guestOnly),
  RouteRule(Routes.forgotPassword, Access.guestOnly),
  RouteRule(Routes.resetPassword, Access.recovery),
  RouteRule(Routes.staffLogin, Access.guestOnly),
  RouteRule(Routes.staffRegister, Access.guestOnly),
  RouteRule(Routes.patient, Access.patient),
  RouteRule(Routes.staff, Access.staff),
  RouteRule(Routes.desk, Access.staff, _deskTeam),
  // The outage log types patients into the database: the same people who register them.
  RouteRule(Routes.outage, Access.staff, _deskTeam),
  RouteRule(Routes.reports, Access.staff),
  RouteRule(Routes.reportsPrediction, Access.staff, _clinical),
  // A diagnosis category is clinical information.
  RouteRule(Routes.reportsDiagnoses, Access.staff, _clinical),
  RouteRule(Routes.reportsPrivacy, Access.staff, _admin),
  RouteRule(Routes.admin, Access.staff, _admin),
];

/// The rule for [path], or null for unknown paths (they show "Page not found").
RouteRule? ruleFor(String path) {
  RouteRule? best;
  for (final rule in routeRules) {
    if (rule.matches(path) && (best == null || rule.prefix.length > best.prefix.length)) best = rule;
  }
  return best;
}

/// Where each kind of user lands after logging in.
String homeFor(SessionSnapshot s) {
  switch (s.kind) {
    case UserKind.patient:
      return Routes.patient;
    case UserKind.staff:
      return switch (s.role!) {
        StaffRole.admin => Routes.admin,
        StaffRole.desk => Routes.desk,
        StaffRole.healthWorker => Routes.staff,
      };
    case UserKind.inactiveStaff:
      return Routes.accountDisabled;
    case UserKind.recovering:
      return Routes.resetPassword;
    case UserKind.loading:
    case UserKind.guest:
      return Routes.landing;
  }
}

/// True when [s] may open [path]. Used by the guard and to hide menu items.
bool canOpen(String path, SessionSnapshot s) {
  final rule = ruleFor(path);
  if (rule == null) return true;
  switch (rule.access) {
    case Access.public:
      return true;
    case Access.guestOnly:
      return !s.isLoggedIn;
    case Access.patient:
      return s.kind == UserKind.patient;
    case Access.staff:
      return s.kind == UserKind.staff && (rule.roles.isEmpty || rule.roles.contains(s.role));
    case Access.recovery:
      return s.kind == UserKind.recovering;
  }
}

/// The role guard. Returns where to send the user instead, or null to let them through.
/// [accountCreated]: the first log in of a new account, for example from the link in the confirmation email.
String? guardRedirect(Uri uri, SessionSnapshot s, {bool accountCreated = false}) {
  final path = uri.path.isEmpty ? Routes.landing : uri.path;
  final rule = ruleFor(path);

  if (s.kind == UserKind.loading) return null;

  // Someone who opened a reset link can do one thing only: choose a new password. The public display
  // stays open because it shows no personal data.
  if (s.kind == UserKind.recovering) {
    if (path == Routes.resetPassword || path == Routes.display || path.startsWith('${Routes.display}/')) return null;
    return Routes.resetPassword;
  }

  if (rule == null) return null;

  // The confirmation link opens the landing page: go on with the sign-up instead.
  if (accountCreated && path == Routes.landing) return homeFor(s);

  // Staff who are pending, rejected or deactivated can only see the public pages.
  if (s.kind == UserKind.inactiveStaff) {
    return rule.access == Access.public ? null : Routes.accountDisabled;
  }

  // Staff created or reset by the admin must set their own password first (Fig. 7).
  if (s.mustChangePassword && path != Routes.staffChangePassword && rule.access != Access.public) {
    return Routes.staffChangePassword;
  }

  switch (rule.access) {
    case Access.public:
      return null;

    case Access.guestOnly:
      if (!s.isLoggedIn) return null;
      final from = safeFrom(uri.queryParameters['from']);
      return (from != null && canOpen(from, s)) ? from : homeFor(s);

    case Access.patient:
      if (s.kind == UserKind.patient) {
        // Basic information and consent come before anything else on the patient site (Fig. 2).
        if (s.needsDetails) return path == Routes.patientSetup ? null : Routes.patientSetup;
        return path == Routes.patientSetup ? Routes.patient : null;
      }
      if (!s.isLoggedIn) return _withFrom(Routes.login, uri);
      return homeFor(s); // staff opening a patient page

    case Access.recovery:
      // The reset page means nothing without a reset link: send people to ask for one.
      return s.isLoggedIn ? homeFor(s) : Routes.forgotPassword;

    case Access.staff:
      if (!s.isLoggedIn) return _withFrom(Routes.staffLogin, uri);
      if (s.kind == UserKind.patient) return Routes.forbidden;
      return canOpen(path, s) ? null : Routes.forbidden;
  }
}

/// Accepts only paths inside this app, so a link cannot send users to another site after login.
String? safeFrom(String? from) {
  if (from == null || from.isEmpty) return null;
  if (!from.startsWith('/') || from.startsWith('//') || from.contains('://')) return null;
  return from;
}

String _withFrom(String loginPath, Uri uri) =>
    Uri(path: loginPath, queryParameters: {'from': uri.toString()}).toString();
