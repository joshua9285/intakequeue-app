import 'package:material_ui/material_ui.dart';

/// One entry in a section's navigation menu.
class NavItem {
  const NavItem(this.label, this.icon, this.route, {this.group});
  final String label;
  final IconData icon;
  final String route;

  /// Heading the item is listed under in the staff menu.
  final String? group;
}

/// Index of the item that owns [location] (longest matching route), or -1.
int selectedNavIndex(List<NavItem> items, String location) {
  var best = -1, bestLength = -1;
  for (var i = 0; i < items.length; i++) {
    final r = items[i].route;
    final hit = location == r || location.startsWith('$r/');
    if (hit && r.length > bestLength) {
      best = i;
      bestLength = r.length;
    }
  }
  return best;
}
