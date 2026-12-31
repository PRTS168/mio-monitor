import 'package:prism_ui/icons/icons.dart';

/// Where a tab leads, on the dock, the bar or the sidebar.
class NavigationDestination {
  const NavigationDestination({required this.glyph, required this.label});

  final Glyph glyph;
  final String label;
}
