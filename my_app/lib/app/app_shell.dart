import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/focus/pomodoro_providers.dart';
import '../features/focus/pomodoro_schedule.dart';
import '../supabase_options.dart';
import '../ui/adaptive/layout_breakpoints.dart';
import '../ui/mobile/mobile_components.dart';
import '../ui/motion/app_motion.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/theme_provider.dart';

/// Adaptive application shell that renders two completely distinct navigation
/// architectures:
/// - **Mobile (`< 840px`):** One-handed bottom [NavigationBar] + floating live
///   Pomodoro pill bar when a session runs in the background.
/// - **Desktop (`>= 840px`):** Multi-pane left command sidebar with keyboard
///   shortcuts (`Alt+1..4`), live chronometer dock, Supabase/Meme Storage
///   connection badge, and inline theme switcher.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PlatformAdaptiveBuilder(
      mobileBuilder: (_) => _MobileAppShell(
        navigationShell: navigationShell,
        onSelect: _onDestinationSelected,
      ),
      desktopBuilder: (_) => _DesktopWorkspaceShell(
        navigationShell: navigationShell,
        onSelect: _onDestinationSelected,
      ),
    );
  }
}

class _ActiveTimerSnapshot {
  const _ActiveTimerSnapshot({
    required this.phaseLabel,
    required this.subject,
    required this.remainingText,
    required this.progress,
    required this.isBreak,
  });

  final String phaseLabel;
  final String subject;
  final String remainingText;
  final double progress;
  final bool isBreak;
}

_ActiveTimerSnapshot? _readActiveTimer(WidgetRef ref) {
  final pomodoro = ref.watch(pomodoroProvider);
  final schedule = pomodoro.activeSchedule;
  if (schedule == null) return null;

  final nowMs =
      ref.watch(pomodoroNowProvider).value ??
      DateTime.now().millisecondsSinceEpoch;
  if (schedule.isCompleted(nowMs)) return null;

  final window = schedule.currentWindow(nowMs) ?? schedule.windows.last;
  final remainingMs = (window.endMs - nowMs).clamp(0, window.durationMs);
  final totalSeconds = (remainingMs / 1000).ceil().clamp(0, 360000);
  final mm = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final ss = (totalSeconds % 60).toString().padLeft(2, '0');
  final progress = window.durationMs == 0
      ? 1.0
      : ((nowMs - window.startMs) / window.durationMs).clamp(0.0, 1.0);
  final isBreak = window.phase != PomodoroPhaseType.focus;
  final phaseLabel = switch (window.phase) {
    PomodoroPhaseType.focus => 'Focus',
    PomodoroPhaseType.shortBreak => 'Break',
    PomodoroPhaseType.longBreak => 'Long Break',
  };

  return _ActiveTimerSnapshot(
    phaseLabel: phaseLabel,
    subject: schedule.subject,
    remainingText: '$mm:$ss',
    progress: progress,
    isBreak: isBreak,
  );
}

class _MobileAppShell extends ConsumerWidget {
  const _MobileAppShell({
    required this.navigationShell,
    required this.onSelect,
  });

  final StatefulNavigationShell navigationShell;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = FocusMemePalette.of(context);
    final activeTimer = _readActiveTimer(ref);
    final showFloatingSessionBar =
        activeTimer != null && navigationShell.currentIndex != 1;

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: showFloatingSessionBar
                ? MobileActiveSessionBar(
                    phaseLabel: activeTimer.phaseLabel,
                    subject: activeTimer.subject,
                    remainingText: activeTimer.remainingText,
                    accentColor: activeTimer.isBreak
                        ? palette.breakAccent
                        : palette.focusAccent,
                    onTap: () => onSelect(1),
                  )
                : const SizedBox.shrink(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: palette.panelBorder)),
            ),
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: onSelect,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  selectedIcon: Icon(Icons.space_dashboard_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.timer_outlined),
                  selectedIcon: Icon(Icons.timer_rounded),
                  label: 'Focus',
                ),
                NavigationDestination(
                  icon: Icon(Icons.shield_outlined),
                  selectedIcon: Icon(Icons.shield_rounded),
                  label: 'Limits',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune_rounded),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopNavSpec {
  const _DesktopNavSpec({
    required this.label,
    required this.caption,
    required this.icon,
    required this.selectedIcon,
    required this.shortcutHint,
  });

  final String label;
  final String caption;
  final IconData icon;
  final IconData selectedIcon;
  final String shortcutHint;
}

class _DesktopWorkspaceShell extends ConsumerWidget {
  const _DesktopWorkspaceShell({
    required this.navigationShell,
    required this.onSelect,
  });

  final StatefulNavigationShell navigationShell;
  final ValueChanged<int> onSelect;

  static const List<_DesktopNavSpec> _destinations = <_DesktopNavSpec>[
    _DesktopNavSpec(
      label: 'Overview',
      caption: 'Daily limits & streaks',
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
      shortcutHint: 'Alt+1',
    ),
    _DesktopNavSpec(
      label: 'Focus Studio',
      caption: 'Pomodoro & Flip Clock',
      icon: Icons.av_timer_outlined,
      selectedIcon: Icons.av_timer_rounded,
      shortcutHint: 'Alt+2',
    ),
    _DesktopNavSpec(
      label: 'App Rules',
      caption: 'Quotas & schedules',
      icon: Icons.policy_outlined,
      selectedIcon: Icons.policy_rounded,
      shortcutHint: 'Alt+3',
    ),
    _DesktopNavSpec(
      label: 'Meme Vault & Prefs',
      caption: 'Supabase storage & sync',
      icon: Icons.perm_media_outlined,
      selectedIcon: Icons.perm_media_rounded,
      shortcutHint: 'Alt+4',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final activeTimer = _readActiveTimer(ref);
    final themeSettings = ref.watch(appThemeSettingsProvider);
    final supabaseReady = SupabaseOptions.isConfigured;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.digit1, alt: true): () =>
            onSelect(0),
        const SingleActivator(LogicalKeyboardKey.digit2, alt: true): () =>
            onSelect(1),
        const SingleActivator(LogicalKeyboardKey.digit3, alt: true): () =>
            onSelect(2),
        const SingleActivator(LogicalKeyboardKey.digit4, alt: true): () =>
            onSelect(3),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: palette.desktopCanvas,
          body: Row(
            children: [
              Container(
                width: 262,
                decoration: BoxDecoration(
                  color: palette.desktopSidebar,
                  border: Border(right: BorderSide(color: palette.panelBorder)),
                ),
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Desktop Brand Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 18, 16),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    palette.focusAccent,
                                    palette.breakAccent,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.bolt_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'FocusMeme',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.3,
                                        ),
                                  ),
                                  Text(
                                    'DESKTOP WORKSPACE',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.1,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: palette.panelBorder),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text(
                          'NAVIGATION',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < _destinations.length; i++)
                        _DesktopSidebarItem(
                          spec: _destinations[i],
                          selected: navigationShell.currentIndex == i,
                          onTap: () => onSelect(i),
                        ),
                      const Spacer(),
                      // Live Focus Dock inside Sidebar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: _DesktopSidebarFocusDock(
                          activeTimer: activeTimer,
                          onOpenFocus: () => onSelect(1),
                          onOpenFlipClock: () => context.push('/clock'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Supabase + Meme Bucket Status Strip & Theme Controls
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: palette.panelBorder),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: supabaseReady
                                        ? palette.storageAccent
                                        : palette.streakAccent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    supabaseReady
                                        ? 'Supabase • memes bucket live'
                                        : 'Local Mode • Credentials later',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Theme',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _ThemeMiniButton(
                                      tooltip: 'System theme',
                                      icon: Icons.brightness_auto_outlined,
                                      selected:
                                          themeSettings.themeMode ==
                                          ThemeMode.system,
                                      onTap: () => ref
                                          .read(
                                            appThemeSettingsProvider.notifier,
                                          )
                                          .setThemeMode(ThemeMode.system),
                                    ),
                                    const SizedBox(width: 4),
                                    _ThemeMiniButton(
                                      tooltip: 'Light theme',
                                      icon: Icons.light_mode_outlined,
                                      selected:
                                          themeSettings.themeMode ==
                                          ThemeMode.light,
                                      onTap: () => ref
                                          .read(
                                            appThemeSettingsProvider.notifier,
                                          )
                                          .setThemeMode(ThemeMode.light),
                                    ),
                                    const SizedBox(width: 4),
                                    _ThemeMiniButton(
                                      tooltip: 'Dark theme',
                                      icon: Icons.dark_mode_outlined,
                                      selected:
                                          themeSettings.themeMode ==
                                          ThemeMode.dark,
                                      onTap: () => ref
                                          .read(
                                            appThemeSettingsProvider.notifier,
                                          )
                                          .setThemeMode(ThemeMode.dark),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: navigationShell),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebarItem extends StatelessWidget {
  const _DesktopSidebarItem({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _DesktopNavSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: DesktopHoverRegion(
        onTap: onTap,
        builder: (context, isHovered) {
          final bg = selected
              ? scheme.primary.withValues(alpha: 0.14)
              : isHovered
              ? scheme.onSurface.withValues(alpha: 0.05)
              : Colors.transparent;
          final fg = selected ? scheme.primary : scheme.onSurface;

          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.28)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected ? spec.selectedIcon : spec.icon,
                  size: 20,
                  color: fg,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spec.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      Text(
                        spec.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  spec.shortcutHint,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DesktopSidebarFocusDock extends StatelessWidget {
  const _DesktopSidebarFocusDock({
    required this.activeTimer,
    required this.onOpenFocus,
    required this.onOpenFlipClock,
  });

  final _ActiveTimerSnapshot? activeTimer;
  final VoidCallback onOpenFocus;
  final VoidCallback onOpenFlipClock;

  @override
  Widget build(BuildContext context) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final timer = activeTimer;

    if (timer == null) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: palette.desktopCanvas,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.nightlight_round,
                  size: 16,
                  color: palette.focusAccent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Desk Clock Ready',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onOpenFlipClock,
                icon: const Icon(Icons.flip_camera_android_outlined, size: 16),
                label: const Text('Open Flip Clock'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final accent = timer.isBreak ? palette.breakAccent : palette.focusAccent;

    return DesktopHoverRegion(
      onTap: onOpenFocus,
      builder: (context, isHovered) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isHovered ? 0.16 : 0.11),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.38)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    timer.phaseLabel.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: accent,
                    ),
                  ),
                  Text(
                    timer.remainingText,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                timer.subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: timer.progress,
                  minHeight: 5,
                  color: accent,
                  backgroundColor: accent.withValues(alpha: 0.18),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ThemeMiniButton extends StatelessWidget {
  const _ThemeMiniButton({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 16,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
