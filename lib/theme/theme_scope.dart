import 'package:flutter/widgets.dart';

import 'theme_controller.dart';

/// Rebuilds any widget that calls [watch] whenever the theme changes.
class KaamThemeScope extends InheritedNotifier<ThemeController> {
  const KaamThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static void watch(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<KaamThemeScope>();
  }
}
