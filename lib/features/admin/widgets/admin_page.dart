import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';

/// The frame every admin page shares: title, one line about it, a wide readable column,
/// and the "Sample data" line while the data is made up.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.source, required this.title, required this.children, this.subtitle});

  final AdminSource source;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      PatientPage(title: title, subtitle: subtitle, maxWidth: 1200, sample: source.isSample, children: children);
}

/// The name of the row whose [idKey] is [id], or [id] itself when it is not in [rows].
String nameIn(List<DbRow> rows, String idKey, Object? id, {String nameKey = 'name'}) {
  for (final r in rows) {
    if (r[idKey] == id) return '${r[nameKey]}';
  }
  return '$id';
}

/// Loads a few tables once for a page (for example services and stations for a dropdown).
mixin LookupLoader<T extends StatefulWidget> on State<T> {
  Map<String, List<DbRow>>? lookups;
  String? lookupError;

  AdminSource get lookupSource;

  /// Table name -> columns to order by.
  Map<String, List<String>> get lookupTables;

  Future<void> loadLookups() async {
    try {
      final result = <String, List<DbRow>>{};
      for (final e in lookupTables.entries) {
        result[e.key] = await lookupSource.rows(e.key, orderBy: e.value);
      }
      if (mounted) {
        setState(() {
          lookups = result;
          lookupError = null;
        });
      }
    } on AdminException catch (e) {
      if (mounted) setState(() => lookupError = e.message);
    } catch (_) {
      if (mounted) setState(() => lookupError = 'This page could not be loaded. Check your internet connection.');
    }
  }

  /// (id, name) pairs of a looked-up table, for dropdowns.
  List<(String, String)> choicesFrom(String table, String idKey, {String nameKey = 'name'}) => [
    for (final r in lookups![table]!) ('${r[idKey]}', '${r[nameKey]}'),
  ];
}
