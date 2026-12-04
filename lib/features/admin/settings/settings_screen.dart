import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';

/// Settings (Fig. 16). Owner: Jane Arianne A. Gaela.
///
/// The RHU rules that are placeholders until RHU Luisiana confirms them: booking window, no-show cutoff,
/// recall limit, and so on. They are rows in `system_settings`, so changing one needs no new version of the app.
/// Each change is written to the audit log by the database.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<DbRow>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.source.rows('system_settings', orderBy: const ['setting_key']);
      if (mounted) {
        setState(() {
          _rows = rows;
          _error = null;
        });
      }
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The settings could not be loaded. Check your internet connection.');
    }
  }

  Future<void> _edit(DbRow row) async {
    final current = row['setting_value'];
    final isFlag = current is bool;
    final isNumber = current is num;
    final saved = await showRecordForm(
      context,
      title: _readable(row['setting_key']),
      editing: true,
      initial: {
        'value': isFlag ? (current ? 'yes' : 'no') : (current is String ? current : jsonEncode(current)),
        'status': row['status'],
      },
      fields: [
        if (isFlag)
          const FieldSpec(
            'value',
            'Value',
            kind: FieldKind.choice,
            required: true,
            choices: [('yes', 'Yes'), ('no', 'No')],
          )
        else
          FieldSpec(
            'value',
            'Value',
            kind: isNumber ? FieldKind.integer : FieldKind.text,
            required: true,
            min: isNumber ? 0 : null,
            max: isNumber ? 99999 : null,
            helper: '${row['description']}',
          ),
        const FieldSpec(
          'status',
          'RHU confirmation',
          kind: FieldKind.choice,
          required: true,
          choices: confirmationChoices,
        ),
      ],
      onSave: (v) {
        final raw = v['value'];
        // Keep the type the setting already has: yes/no, a number, or words.
        final Object? value = isFlag ? raw == 'yes' : (isNumber ? _number(raw) : raw);
        return widget.source.update(
          'system_settings',
          {'setting_key': row['setting_key']},
          {'setting_value': value, 'status': v['status']},
        );
      },
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Setting saved.')));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AdminPage(
      source: widget.source,
      title: 'Settings',
      subtitle: 'RHU rules that stay editable until RHU Luisiana confirms them. Each change is audit-logged.',
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (rows == null)
          const PageLoading()
        else if (rows.isEmpty)
          const PageBanner(
            'No settings yet. They are created when the RHU setup data is loaded.',
            icon: Icons.info_outline,
          )
        else
          SectionCard(title: 'Rules', children: [for (final r in rows) _ruleTile(context, r, text, scheme)]),
      ],
    );
  }
}

extension on _SettingsScreenState {
  /// One rule. The value, status and Edit button sit beside the text on a wide screen and under it on a phone
  /// or with large text, where a side-by-side tile would run out of room (WCAG 1.4.4).
  Widget _ruleTile(BuildContext context, Map<String, dynamic> r, TextTheme text, ColorScheme scheme) {
    final stacked = MediaQuery.sizeOf(context).width < 700 || MediaQuery.textScalerOf(context).scale(16) > 20;
    final controls = Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(_show(r['setting_value']), style: text.titleMedium),
        Text(confirmationLabel(r['status']), style: text.bodyMedium),
        OutlinedButton(onPressed: () => _edit(r), child: const Text('Edit')),
      ],
    );
    final detail = Text('${r['description']}', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_readable(r['setting_key']), style: text.titleMedium),
      subtitle: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [detail, const SizedBox(height: 8), controls],
            )
          : detail,
      trailing: stacked ? null : controls,
    );
  }
}

/// "booking_window_days" -> "Booking window days"
String _readable(Object? key) {
  final s = '$key'.replaceAll('_', ' ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

String _show(Object? v) => switch (v) {
  true => 'Yes',
  false => 'No',
  String s => s,
  _ => jsonEncode(v),
};

Object? _number(Object? raw) {
  final n = num.tryParse('$raw');
  if (n == null) return raw;
  return n == n.toInt() ? n.toInt() : n;
}
