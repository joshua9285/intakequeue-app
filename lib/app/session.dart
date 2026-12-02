import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models/new_account.dart';
import '../data/models/staff_profile.dart';
import '../data/models/staff_role.dart';
import '../data/repositories/auth_repository.dart';

/// Who is using the app right now. The router's role guard decides from this alone.
enum UserKind {
  /// Still checking the saved login when the app opens.
  loading,

  /// Not logged in: patient-site visitor or the public display.
  guest,

  /// Logged in with no staff profile: a patient account (account holder).
  patient,

  /// Logged in as approved, active staff with a role.
  staff,

  /// Logged in as staff who may not work yet: waiting for admin approval, rejected or deactivated.
  inactiveStaff,
}

/// An unchanging picture of the session, easy to test.
@immutable
class SessionSnapshot {
  const SessionSnapshot._(this.kind, {this.staff, this.needsDetails = false});

  const SessionSnapshot.loading() : this._(UserKind.loading);
  const SessionSnapshot.guest() : this._(UserKind.guest);
  const SessionSnapshot.patient({bool needsDetails = false}) : this._(UserKind.patient, needsDetails: needsDetails);
  const SessionSnapshot.staff(StaffProfile profile) : this._(UserKind.staff, staff: profile);
  const SessionSnapshot.inactiveStaff(StaffProfile profile) : this._(UserKind.inactiveStaff, staff: profile);

  final UserKind kind;

  /// Set for staff and inactive staff only.
  final StaffProfile? staff;

  /// A patient account without its basic information and consent yet.
  final bool needsDetails;

  StaffRole? get role => kind == UserKind.staff ? staff?.role : null;
  bool get isLoggedIn => kind == UserKind.patient || kind == UserKind.staff || kind == UserKind.inactiveStaff;
  bool get mustChangePassword => kind == UserKind.staff && (staff?.mustChangePassword ?? false);
}

/// Holds the current session and tells the router when it changes.
abstract class SessionController extends ChangeNotifier {
  SessionSnapshot get snapshot;

  /// [identifier] is an email, mobile number or username.
  Future<void> signIn({required String identifier, required String password});

  /// Makes an account. True when it is logged in at once; false when the email must be confirmed first.
  Future<bool> signUp(NewAccount account);

  /// Reads the profile again, for example after the basic information is saved.
  Future<void> refresh();

  Future<void> signOut();
}

/// The real session, backed by Supabase Auth and `user_profiles` / `staff_profiles`.
class SupabaseSessionController extends SessionController {
  SupabaseSessionController(this._auth);

  final AuthRepository _auth;
  StreamSubscription<Object>? _subscription;
  SessionSnapshot _snapshot = const SessionSnapshot.loading();

  @override
  SessionSnapshot get snapshot => _snapshot;

  /// Reads the saved login, then follows every sign-in, sign-out and token refresh.
  Future<void> start() async {
    await _reload();
    _subscription = _auth.authChanges.listen((_) => _reload(), onError: (_) {});
  }

  Future<void> _reload() async {
    if (_auth.currentSession == null) {
      _set(const SessionSnapshot.guest());
      return;
    }
    try {
      final profile = await _auth.fetchOwnStaffProfile();
      if (profile == null) {
        _set(SessionSnapshot.patient(needsDetails: !await _auth.hasOwnPatientRecord()));
      } else if (profile.canWork) {
        _set(SessionSnapshot.staff(profile));
      } else {
        _set(SessionSnapshot.inactiveStaff(profile));
      }
    } catch (_) {
      // Offline or the profile could not be read: treat as logged out rather than guess a role.
      _set(const SessionSnapshot.guest());
    }
  }

  void _set(SessionSnapshot next) {
    _snapshot = next;
    notifyListeners();
  }

  @override
  Future<void> signIn({required String identifier, required String password}) async {
    await _auth.signIn(identifier: identifier, password: password);
    await _reload();
  }

  @override
  Future<bool> signUp(NewAccount account) async {
    final loggedIn = await _auth.signUp(account);
    if (loggedIn) await _reload();
    return loggedIn;
  }

  @override
  Future<void> refresh() => _reload();

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    _set(const SessionSnapshot.guest());
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// Gives every screen access to the session: `SessionScope.of(context)`.
class SessionScope extends InheritedNotifier<SessionController> {
  const SessionScope({super.key, required SessionController session, required super.child}) : super(notifier: session);

  static SessionController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
