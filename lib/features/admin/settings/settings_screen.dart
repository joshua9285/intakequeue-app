import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';
import 'setting_rules.dart';
import '../../../core/widgets/paragraph.dart';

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
    final rule = settingRules[row['setting_key']];
    final saved = await showRecordForm(
      context,
      title: settingTitle(row['setting_key']),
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
            rule?.unit ?? 'Value',
            kind: isNumber ? FieldKind.integer : FieldKind.text,
            required: true,
            min: isNumber ? (rule?.min ?? 0) : null,
            max: isNumber ? (rule?.max ?? 99999) : null,
            helper: rule == null
                ? '${row['description']}'
                : '${'${row['description']}'.replaceAll(RegExp(r'\.$'), '')}. From ${rule.min} to ${rule.max}.',
          ),
        const FieldSpec(
          'status',
          'RHU confirmation',
          kind: FieldKind.choice,
          required: true,
          choices: confirmationChoices,
        ),
      ],
      check: (v, _) => _clash('${row['setting_key']}', _number(v['value'])),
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

  /// The value of another setting, as a number, or null when it is not set.
  num? _valueOf(String key) {
    final v = _rows?.where((r) => r['setting_key'] == key).firstOrNull?['setting_value'];
    return v is num ? v : num.tryParse('${v ?? ''}');
  }

  /// Rules that must fit together. A late patient keeps the booked place for the grace period, and becomes a
  /// no-show after the cutoff (supabase/migrations/20261204000000_queue_and_booking_gaps.sql), so the grace
  /// period cannot be longer than the cutoff: the patient would be a no-show while still allowed to be late.
  (String, String)? _clash(String key, Object? value) {
    if (value is! num) return null;
    if (key == 'late_grace_minutes') {
      final cutoff = _valueOf('no_show_cutoff_minutes');
      if (cutoff != null && value > cutoff) {
        return (
          'value',
          'Cannot be more than the No-show cutoff ($cutoff minutes), or a late patient becomes a no-show while still within the grace period',
        );
      }
    }
    if (key == 'no_show_cutoff_minutes') {
      final grace = _valueOf('late_grace_minutes');
      if (grace != null && value < grace) {
        return (
          'value',
          'Cannot be less than the Grace period for late patients ($grace minutes), or a late patient becomes a no-show while still within the grace period',
        );
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AdminPage(
      source: widget.source,
      title: 'Settings',
      subtitle: 'The RHU rules the system follows, like how far ahead patients may book. Every change is kept in the Audit log.',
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
          SectionCard(
            title: 'Rules',
            children: [
              RhuConfirmationLine(
                rows: rows,
                name: _title,
                confirmAll: (open) async {
                  try {
                    for (final r in open) {
                      await widget.source.update(
                        'system_settings',
                        {'setting_key': r['setting_key']},
                        {'status': 'confirmed'},
                      );
                    }
                  } finally {
                    await _load();
                  }
                },
              ),
              for (final r in rows) _ruleTile(context, r, text, scheme),
            ],
          ),
      ],
    );
  }
}

extension on _SettingsScreenState {
  String _title(Map<String, dynamic> r) => settingTitle(r['setting_key']);

  /// One rule. Edit comes first, as in the Actions column of the admin tables, and names the rule for screen
  /// readers. The value sits on the right on a wide screen, and under the text on a phone or with large text,
  /// where a side-by-side row would run out of room (WCAG 1.4.4).
  Widget _ruleTile(BuildContext context, Map<String, dynamic> r, TextTheme text, ColorScheme scheme) {
    final stacked = MediaQuery.sizeOf(context).width < 700 || MediaQuery.textScalerOf(context).scale(16) > 20;
    final edit = Tooltip(
      message: 'Edit ${_title(r)}',
      child: TextButton.icon(
        onPressed: () => _edit(r),
        icon: const Icon(Icons.edit_outlined, size: 20),
        label: const Text('Edit'),
      ),
    );
    final value = Text(_withUnit(r['setting_key'], r['setting_value']), style: text.titleMedium);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_title(r), style: text.titleMedium),
        Paragraph('${r['description']}', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        if (stacked) ...[const SizedBox(height: 4), value],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          edit,
          const SizedBox(width: 12),
          // The text keeps a set width, so on a wide screen each value sits beside its rule, in one column,
          // not at the far edge of the page.
          if (stacked) Expanded(child: words) else Flexible(child: SizedBox(width: 560, child: words)),
          if (!stacked) ...[const SizedBox(width: 24), value],
        ],
      ),
    );
  }
}

/// "30 days", "3 times"; other values as they are.
String _withUnit(Object? key, Object? value) {
  // The report rule says what it does: a bare "0" or "5" means nothing to a reader.
  if (key == 'small_count_threshold' && value is num) {
    return value <= 1 ? 'Off: every count shown' : 'Counts under ${_show(value)} hidden';
  }
  final word = settingRules[key]?.word ?? '';
  return value is num && word.isNotEmpty ? '${_show(value)} $word' : _show(value);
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
