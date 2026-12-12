import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/limits/limits_providers.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/theme_provider.dart';
import 'router.dart';

/// Root widget of FocusMeme.
///
/// Wraps [MaterialApp.router] with the centralized Material UI [AppTheme]
/// system (Light, Dark, and optional pure-black AMOLED mode).
class FocusMemeApp extends ConsumerWidget {
  const FocusMemeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep native blocker storage synced with live limit updates.
    ref.watch(limitsNativeSyncProvider);
    final router = ref.watch(routerProvider);
    final themeSettings = ref.watch(appThemeSettingsProvider);

    return MaterialApp.router(
      title: 'FocusMeme',
      debugShowCheckedModeBanner: false,
      themeMode: themeSettings.themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(amoled: themeSettings.amoledDark),
      themeAnimationDuration: const Duration(milliseconds: 260),
      themeAnimationCurve: Curves.easeOutCubic,
      routerConfig: router,
    );
  }
}
