import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';
import 'language_bar.dart';
import 'public_bar.dart';

/// A full-page message with one action: not found, not allowed, account disabled.
class MessagePage extends StatelessWidget {
  const MessagePage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    this.actionRoute,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final String? actionRoute;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: const PublicBar(),
      // The language and text size strip, like every other public page (the phone menu does not repeat it).
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LanguageBar(),
          Expanded(child: _body(context, text)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, TextTheme text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              context.tr(title),
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(context.tr(message), style: text.bodyLarge, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onAction ?? () => context.go(actionRoute ?? '/'),
              child: Text(context.tr(actionLabel)),
            ),
          ],
        ),
      ),
    ),
  );
}
