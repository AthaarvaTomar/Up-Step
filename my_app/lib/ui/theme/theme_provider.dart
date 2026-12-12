import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted Material UI appearance settings (light / dark / system + AMOLED).
class AppThemeSettings {
  const AppThemeSettings({
    this.themeMode = ThemeMode.system,
    this.amoledDark = false,
  });

  final ThemeMode themeMode;
  final bool amoledDark;

  AppThemeSettings copyWith({
    ThemeMode? themeMode,
    bool? amoledDark,
  }) {
    return AppThemeSettings(
      themeMode: themeMode ?? this.themeMode,
      amoledDark: amoledDark ?? this.amoledDark,
    );
  }
}

class AppThemeNotifier extends Notifier<AppThemeSettings> {
  static const String _prefThemeMode = 'ui_theme_mode';
  static const String _prefAmoledDark = 'ui_amoled_dark';

  bool _loaded = false;

  @override
  AppThemeSettings build() {
    if (!_loaded) {
      _loaded = true;
      unawaited(_load());
    }
    return const AppThemeSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawMode = prefs.getString(_prefThemeMode);
      final amoled = prefs.getBool(_prefAmoledDark) ?? false;
      final mode = switch (rawMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      state = AppThemeSettings(themeMode: mode, amoledDark: amoled);
    } catch (_) {
      // Fall back to system defaults in headless test environments.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      await prefs.setString(_prefThemeMode, raw);
    } catch (_) {}
  }

  Future<void> setAmoledDark(bool enabled) async {
    state = state.copyWith(amoledDark: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefAmoledDark, enabled);
    } catch (_) {}
  }
}

final appThemeSettingsProvider =
    NotifierProvider<AppThemeNotifier, AppThemeSettings>(
      AppThemeNotifier.new,
    );
