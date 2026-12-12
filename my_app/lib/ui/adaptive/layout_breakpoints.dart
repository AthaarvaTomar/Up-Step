import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Distinct UX architecture target:
/// - [mobile]: Touch-first Android handheld layout (bottom nav, stacked cards,
///   bottom sheets, radial thumb steppers).
/// - [desktop]: Pointer/keyboard-first Desktop workspace (left command sidebar,
///   multi-pane split views, structured data tables, persistent inspectors).
enum AppFormFactor {
  mobile,
  desktop,
}

/// Optional override used in tests or previews to force a specific form factor.
class FormFactorOverride extends InheritedWidget {
  const FormFactorOverride({
    super.key,
    required this.formFactor,
    required super.child,
  });

  final AppFormFactor formFactor;

  static AppFormFactor? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<FormFactorOverride>()
        ?.formFactor;
  }

  @override
  bool updateShouldNotify(FormFactorOverride oldWidget) =>
      formFactor != oldWidget.formFactor;
}

/// Resolves whether the active surface should render the Desktop Workspace UI
/// or the Mobile Handheld UI.
class AdaptiveLayout {
  AdaptiveLayout._();

  static AppFormFactor formFactorOf(BuildContext context) {
    final override = FormFactorOverride.maybeOf(context);
    if (override != null) return override;

    final width = MediaQuery.sizeOf(context).width;
    return width >= AppBreakpoints.md
        ? AppFormFactor.desktop
        : AppFormFactor.mobile;
  }

  static bool isDesktop(BuildContext context) =>
      formFactorOf(context) == AppFormFactor.desktop;

  static bool isWideDesktop(BuildContext context) =>
      isDesktop(context) && MediaQuery.sizeOf(context).width >= AppBreakpoints.lg;

  static bool get isNativeAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isNativeDesktopOS =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);
}

/// Renders completely distinct widget subtrees for Mobile vs Desktop so neither
/// platform looks like a stretched or squished port of the other.
class PlatformAdaptiveBuilder extends StatelessWidget {
  const PlatformAdaptiveBuilder({
    super.key,
    required this.mobileBuilder,
    required this.desktopBuilder,
  });

  final WidgetBuilder mobileBuilder;
  final WidgetBuilder desktopBuilder;

  @override
  Widget build(BuildContext context) {
    final isDesktop = AdaptiveLayout.isDesktop(context);
    return isDesktop ? desktopBuilder(context) : mobileBuilder(context);
  }
}
