import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import 'router.dart';
import 'session.dart';
import 'theme.dart';
import 'theme_mode.dart';

/// The whole app: one Flutter web build serving the patient site, staff site,
/// public display, reports and admin, separated by URL and guarded by role.
class IntakeQueueApp extends StatefulWidget {
  const IntakeQueueApp({super.key, required this.session, this.theme});

  final SessionController session;

  /// The saved light or dark choice. Follows the device when not given.
  final ThemeController? theme;

  @override
  State<IntakeQueueApp> createState() => _IntakeQueueAppState();
}

class _IntakeQueueAppState extends State<IntakeQueueApp> {
  late final ThemeController _theme = widget.theme ?? ThemeController();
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
          ),
        ),
      ),
    );
  }
}
