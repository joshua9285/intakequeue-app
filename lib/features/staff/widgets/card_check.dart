import 'package:material_ui/material_ui.dart';

import '../../../data/models/desk.dart';
import '../../../core/widgets/paragraph.dart';

/// PhilHealth and PWD details. Patients who book online only tick that they have a card;
/// the desk sees the card and types its number here, which is the check.
class CardCheck extends StatefulWidget {
  const CardCheck({
    super.key,
    required this.initial,
    required this.onChanged,
    this.showUncheckedHint = false,
    this.requireNumbers = true,
  });

  final CardDetails initial;
  final ValueChanged<CardDetails> onChanged;

  /// Say "ask to see the card" when a card is ticked but its number is missing.
  final bool showUncheckedHint;

  /// False at check-in: a patient who forgot the card is still served, so an empty number
  /// is allowed there; a wrong one is still refused.
  final bool requireNumbers;

  /// Same rule as `patients.philhealth_no`: 12 digits, dashes optional.
  static String? philhealthNumber(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Type the number from the card';
    return RegExp(r'^[0-9]{2}-?[0-9]{9}-?[0-9]$').hasMatch(v)
        ? null
        : 'PhilHealth number has 12 digits, like 12-345678901-2';
  }

  /// PWD ID numbers differ by town, but all are mostly digits, like 04-3412-000-0001234. At least 6 digits;
  /// letters, dashes and spaces allowed. A single letter or a made-up word is refused.
  static String? pwdIdNumber(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Type the number from the card';
    final digits = RegExp(r'[0-9]').allMatches(v).length;
    return RegExp(r'^[A-Za-z0-9 -]+$').hasMatch(v) && digits >= 6
        ? null
        : 'PWD ID number has at least 6 digits, like 04-3412-000-0001234';
  }

  /// The PWD card was seen and its number looks real: only then is the PWD priority offered.
  static bool pwdSeen(CardDetails cards) => cards.isPwd && pwdIdNumber(cards.pwdIdNo) == null;

  @override
  State<CardCheck> createState() => _CardCheckState();
}

class _CardCheckState extends State<CardCheck> {
  late CardDetails _cards = widget.initial;
  late final _philhealthNo = TextEditingController(text: widget.initial.philhealthNo ?? '');
  late final _pwdId = TextEditingController(text: widget.initial.pwdIdNo ?? '');
  late final _disability = TextEditingController(text: widget.initial.disabilityType ?? '');

  static const _memberships = [
    ('member', 'Member'),
    ('dependent', 'Dependent'),
    ('none', 'None'),
    ('unknown', 'Not sure'),
  ];

  @override
  void dispose() {
    for (final c in [_philhealthNo, _pwdId, _disability]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(CardDetails cards) {
    setState(() => _cards = cards);
    widget.onChanged(cards);
  }

  bool get _unchecked =>
      (_cards.hasPhilhealth && _philhealthNo.text.trim().isEmpty) || (_cards.isPwd && _pwdId.text.trim().isEmpty);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('PhilHealth', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, label) in _memberships)
              ChoiceChip(
                label: Text(label),
                selected: _cards.philhealthMembership == value,
                onSelected: (_) => _set(_cards.copyWith(philhealthMembership: value)),
              ),
          ],
        ),
        if (_cards.hasPhilhealth) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _philhealthNo,
            decoration: const InputDecoration(labelText: 'PhilHealth number', hintText: '12-345678901-2'),
            keyboardType: TextInputType.number,
            validator: (v) => !widget.requireNumbers && (v ?? '').trim().isEmpty ? null : CardCheck.philhealthNumber(v),
            onChanged: (v) => _set(_cards.copyWith(philhealthNo: v.trim())),
          ),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('PWD'),
          subtitle: const Text('Has a PWD ID card'),
          value: _cards.isPwd,
          onChanged: (v) => _set(_cards.copyWith(isPwd: v)),
        ),
        if (_cards.isPwd) ...[
          TextFormField(
            controller: _pwdId,
            decoration: const InputDecoration(labelText: 'PWD ID number'),
            validator: (v) => !widget.requireNumbers && (v ?? '').trim().isEmpty ? null : CardCheck.pwdIdNumber(v),
            onChanged: (v) => _set(_cards.copyWith(pwdIdNo: v.trim())),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _disability,
            decoration: const InputDecoration(labelText: 'Disability type (optional)'),
            onChanged: (v) => _set(_cards.copyWith(disabilityType: v.trim())),
          ),
        ],
        if (widget.showUncheckedHint && _unchecked) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.badge_outlined, size: 20, color: scheme.secondary),
              const SizedBox(width: 8),
              Expanded(child: Paragraph('Ask to see the card, then type its number.', style: text.bodyMedium)),
            ],
          ),
        ],
      ],
    );
  }
}
