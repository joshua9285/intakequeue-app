import 'dart:async';

import 'package:flutter/widgets.dart';

/// Tells the staff pages when the server has been out of reach for a while, so staff switch to
/// the paper log (Fig. 21). It reads one small row every [every]; after [offlineAfter] of failed
/// reads it is [offline]. The 5 minutes are fixed in the app (there is no setting for it yet).
class ConnectionWatch extends ChangeNotifier {
  ConnectionWatch({
    required this.ping,
    this.every = const Duration(seconds: 60),
    this.offlineAfter = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// One cheap read of the server.
  final Future<void> Function() ping;
  final DateTime Function() _now;
  final Duration every;
  final Duration offlineAfter;

  Timer? _timer;
  DateTime? _firstFailure;
  bool _offline = false;

  bool get offline => _offline;

  void start() {
    _timer ??= Timer.periodic(every, (_) => _check());
  }

  Future<void> _check() async {
    try {
      await ping();
      succeeded();
    } on Object {
      failed();
    }
  }

  void succeeded() {
    _firstFailure = null;
    _set(false);
  }

  void failed() {
    final first = _firstFailure ??= _now();
    _set(_now().difference(first) >= offlineAfter);
  }

  void _set(bool value) {
    if (value == _offline) return;
    _offline = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Makes the [ConnectionWatch] reachable from every staff page.
class ConnectionScope extends InheritedNotifier<ConnectionWatch> {
  const ConnectionScope({super.key, required ConnectionWatch watch, required super.child}) : super(notifier: watch);

  /// Null in tests and previews that do not watch the connection.
  static ConnectionWatch? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ConnectionScope>()?.notifier;
}
