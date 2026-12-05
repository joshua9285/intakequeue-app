import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/language.dart';
import '../../app/session.dart';

/// Logs people out after a period without use, so a phone or desk computer left open does not stay open
/// to the next person. Staff 60 minutes (1 hour), patients 30 (set by the team, see docs/security/standards-checklist.md).
/// One minute before, a notice offers "Stay logged in". The last activity is saved on this browser, so
/// closing the browser and coming back later also ends the login, and activity in another tab counts.
/// The public display has no login, so it is never affected.
class IdleGuard extends StatefulWidget {
  const IdleGuard({
    super.key,
    required this.session,
    required this.child,
    this.staffAfter = const Duration(minutes: 60),
    this.patientAfter = const Duration(minutes: 30),
    this.warnFor = const Duration(minutes: 1),
    this.tick = const Duration(seconds: 1),
    this.now,
  });

  final SessionController session;
  final Widget child;
  final Duration staffAfter, patientAfter, warnFor, tick;

  /// Replaced in tests.
  final DateTime Function()? now;

  @override
  State<IdleGuard> createState() => _IdleGuardState();
}

class _IdleGuardState extends State<IdleGuard> {
  static const _key = 'last_activity_ms';
  static const _saveEvery = Duration(seconds: 15);

  late DateTime _last = _now();
  DateTime _saved = DateTime.fromMillisecondsSinceEpoch(0);
  bool _warning = false;
  Duration? _endedAfter; // shown once after an automatic log out
  bool _wasLoggedIn = false;
  Timer? _timer;

  DateTime _now() => (widget.now ?? DateTime.now)();

  Duration? get _limit {
    switch (widget.session.snapshot.kind) {
      case UserKind.patient:
        return widget.patientAfter;
      case UserKind.staff:
      case UserKind.inactiveStaff:
        return widget.staffAfter;
      case UserKind.recovering: // a reset link is open: the link itself expires
      case UserKind.loading:
      case UserKind.guest:
        return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _wasLoggedIn = widget.session.snapshot.isLoggedIn;
    widget.session.addListener(_onSession);
    HardwareKeyboard.instance.addHandler(_onKey);
    _timer = Timer.periodic(widget.tick, (_) => _check());
    _restore();
  }

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  /// A login that was left open while the browser was closed ends here.
  Future<void> _restore() async {
    final stored = await _readStored();
    if (!mounted || stored == null) return;
    // The saved time is the truth about the last use, even when it is hours old.
    _last = stored.isAfter(_now()) ? _now() : stored;
    await _check();
  }

  void _onSession() {
    final loggedIn = widget.session.snapshot.isLoggedIn;
    if (loggedIn && !_wasLoggedIn) {
      _touch(force: true); // a fresh login starts a fresh clock
      if (_endedAfter != null) setState(() => _endedAfter = null);
    }
    if (!loggedIn && _warning) setState(() => _warning = false);
    _wasLoggedIn = loggedIn;
  }

  bool _onKey(KeyEvent event) {
    _touch();
    return false;
  }

  void _touch({bool force = false}) {
    if (_warning && !force) return; // once warned, only "Stay logged in" counts
    _last = _now();
    if (force || _now().difference(_saved) >= _saveEvery) _save();
  }

  Future<void> _check() async {
    final limit = _limit;
    if (limit == null || !mounted) {
      if (_warning && mounted) setState(() => _warning = false);
      return;
    }
    // Another tab of the same browser may have been used more recently.
    final stored = await _readStored(refresh: true);
    if (!mounted) return;
    if (stored != null && stored.isAfter(_last) && !stored.isAfter(_now())) {
      _last = stored;
      if (_warning) setState(() => _warning = false);
    }
    final idle = _now().difference(_last);
    if (idle >= limit) {
      _warning = false;
      setState(() => _endedAfter = limit);
      await _clear();
      await widget.session.signOut();
    } else if (idle >= limit - widget.warnFor) {
      if (!_warning) setState(() => _warning = true);
    } else if (_warning) {
      setState(() => _warning = false);
    }
  }

  Future<DateTime?> _readStored({bool refresh = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (refresh) await prefs.reload();
      final ms = prefs.getInt(_key);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      return null;
    }
  }

  Future<void> _save() async {
    _saved = _now();
    try {
      (await SharedPreferences.getInstance()).setInt(_key, _last.millisecondsSinceEpoch);
    } catch (_) {
      // Without storage the timer in this tab still works.
    }
  }

  Future<void> _clear() async {
    try {
      (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }

  void _stay() {
    setState(() => _warning = false);
    _touch(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final limit = _limit;
    final left = limit == null ? Duration.zero : limit - _now().difference(_last);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _touch(),
      onPointerMove: (_) => _touch(),
      onPointerSignal: (_) => _touch(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_warning)
            _Notice(
              message: context.tr('For your safety you will be logged out in {v} seconds.', {'v': left.inSeconds.clamp(0, 999)}),
              action: 'Stay logged in',
              onPressed: _stay,
            ),
          if (_endedAfter != null && !widget.session.snapshot.isLoggedIn)
            _Notice(
              message:
                  context.tr('You were logged out after {inMinutes} minutes without use. Log in again to continue.', {'inMinutes': _endedAfter!.inMinutes}),
              action: 'Close',
              onPressed: () => setState(() => _endedAfter = null),
            ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.action, required this.onPressed});

  final String message, action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      left: 16,
      right: 16,
      bottom: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Semantics(
            liveRegion: true,
            child: Material(
              elevation: 6,
              color: scheme.inverseSurface,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(context.tr(message), style: TextStyle(color: scheme.onInverseSurface)),
                    ),
                    TextButton(
                      onPressed: onPressed,
                      child: Text(context.tr(action), style: TextStyle(color: scheme.inversePrimary)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
