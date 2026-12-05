import 'package:material_ui/material_ui.dart';

import '../../../data/models/desk.dart';
import '../../../core/widgets/paragraph.dart';

/// The priority lane, confirmed by staff (patients cannot choose it themselves).
/// Senior citizen is suggested from its age and PWD once the PWD card is checked;
/// Pregnant is only chosen after asking. The suggestion is chosen until staff pick another.
class PriorityPicker extends StatefulWidget {
  const PriorityPicker({
    super.key,
    required this.groups,
    required this.age,
    required this.pwdChecked,
    required this.onChanged,
    this.initial,
  });

  final List<PriorityGroup> groups;
  final int? age;
  final bool pwdChecked;

  /// The chosen group code, or null for none.
  final ValueChanged<String?> onChanged;
  final String? initial;

  @override
  State<PriorityPicker> createState() => _PriorityPickerState();
}

class _PriorityPickerState extends State<PriorityPicker> {
  String? _chosen;
  bool _touched = false;

  String? get _suggested {
    final age = widget.age;
    for (final g in widget.groups) {
      if (g.minAge != null && age != null && age >= g.minAge!) return g.code;
    }
    if (widget.pwdChecked && widget.groups.any((g) => g.code == 'pwd')) return 'pwd';
    return null;
  }

  @override
  void initState() {
    super.initState();
    _chosen = widget.initial ?? _suggested;
    // Tell the screen what is chosen at the start, suggestion included.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onChanged(_chosen);
    });
  }

  @override
  void didUpdateWidget(PriorityPicker old) {
    super.didUpdateWidget(old);
    // A card checked later changes the suggestion, unless staff already picked.
    if (!_touched && (old.age != widget.age || old.pwdChecked != widget.pwdChecked)) {
      final next = _suggested;
      if (next != _chosen) {
        _chosen = next;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onChanged(_chosen);
        });
      }
    }
  }

  void _pick(String? code) {
    setState(() {
      _touched = true;
      _chosen = code;
    });
    widget.onChanged(code);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final suggested = _suggested;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Priority lane', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Paragraph('Confirm by seeing an ID or asking. Pregnant is asked, never assumed.', style: text.bodyMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(label: const Text('None'), selected: _chosen == null, onSelected: (_) => _pick(null)),
            for (final g in widget.groups)
              ChoiceChip(
                selected: _chosen == g.code,
                onSelected: (_) => _pick(g.code),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(g.label),
                    if (g.code == suggested) ...[
                      const SizedBox(width: 6),
                      Text('Suggested', style: text.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
