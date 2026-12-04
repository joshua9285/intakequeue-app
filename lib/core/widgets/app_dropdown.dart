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
  });

  final String label;

  /// A line under the field that says what the choice is for.
  final String? helper;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final T? value;
  final String? Function(T?)? validator;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DropdownMenuFormField<T>(
      initialSelection: value,
      label: Text(context.tr(label)),
      helperText: helper == null ? null : context.tr(helper!),
      expandedInsets: EdgeInsets.zero,
      menuHeight: 340,
      requestFocusOnTap: false,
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
            trailingIcon: item == value ? Icon(Icons.check, color: scheme.secondary) : null,
          ),
      ],
    );
  }
}
