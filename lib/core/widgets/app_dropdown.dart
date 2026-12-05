import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';

/// The one dropdown of the app. Its look is in AppTheme (dropdownMenuTheme).
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
    this.value,
    this.validator,
    this.helper,
    this.enabled = true,
    this.searchable = false,
  });

  /// True for a long list, like every time slot of every service: typing in the field narrows the list.
  final bool searchable;

  /// False for a value that cannot change here: the field is greyed out and does not open, like a locked text field.
  final bool enabled;

  final String label;

  /// A line under the field that says what the choice is for.
  final String? helper;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final T? value;
  final String? Function(T?)? validator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final field = DropdownMenuFormField<T>(
      initialSelection: value,
      enabled: enabled,
      label: Text(context.tr(label)),
      expandedInsets: EdgeInsets.zero,
      menuHeight: 340,
      requestFocusOnTap: searchable,
      enableFilter: searchable,
      enableSearch: false,
      trailingIcon: const Icon(Icons.expand_more),
      selectedTrailingIcon: const Icon(Icons.expand_less),
      onSelected: onChanged,
      validator: validator,
      dropdownMenuEntries: [
        for (final (item, text) in items)
          DropdownMenuEntry(
            value: item,
            label: text,
            // Long choices wrap onto a second line instead of running off the menu.
            labelWidget: Text(text, softWrap: true),
            trailingIcon: item == value ? Icon(Icons.check, color: scheme.secondary) : null,
          ),
      ],
    );
    if (helper == null) return field;
    // Under the field as plain text, not the field's own helper line, which shows one line only and cuts the rest.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            context.tr(helper!),
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
