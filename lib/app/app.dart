import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import 'router.dart';
import 'session.dart';
import 'theme.dart';

/// The whole app: one Flutter web build serving the patient site, staff site,
/// public display, reports and admin, separated by URL and guarded by role.
class IntakeQueueApp extends StatefulWidget {
  const IntakeQueueApp({super.key, required this.session});

  final SessionController session;

  @override
  State<IntakeQueueApp> createState() => _IntakeQueueAppState();
}

class _IntakeQueueAppState extends State<IntakeQueueApp> {
  late final GoRouter _router = buildRouter(widget.session);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: widget.session,
      child: MaterialApp.router(
        title: AppText.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router,
      ),
    );
  }
}
