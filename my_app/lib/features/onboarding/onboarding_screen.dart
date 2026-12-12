import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../native/blocker_channel.dart';
import '../../native/blocker_models.dart';
import '../../ui/adaptive/layout_breakpoints.dart';
import '../../ui/desktop/desktop_components.dart';
import '../../ui/mobile/mobile_components.dart';
import '../../ui/motion/app_motion.dart';
import '../../ui/theme/app_theme.dart';
import '../limits/limits_providers.dart';
import 'permissions_provider.dart';

/// Onboarding & Android Enforcement Permissions screen with separate Mobile
/// touch checklist vs Desktop 2-column Companion Architecture console.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  void _finish(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(permissionStatusProvider);
    final channel = ref.read(blockerChannelProvider);

    return PlatformAdaptiveBuilder(
      mobileBuilder: (_) => _buildMobileOnboarding(
        context: context,
        ref: ref,
        statusAsync: statusAsync,
        channel: channel,
      ),
      desktopBuilder: (_) => _buildDesktopOnboarding(
        context: context,
        ref: ref,
        statusAsync: statusAsync,
        channel: channel,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // MOBILE HANDHELD SETUP (< 840px)
  // -------------------------------------------------------------------------

  Widget _buildMobileOnboarding({
    required BuildContext context,
    required WidgetRef ref,
    required AsyncValue<BlockerStatus> statusAsync,
    required BlockerChannel channel,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Permissions & Setup')),
      body: statusAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Could not check permissions: $error'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () =>
                      ref.read(permissionStatusProvider.notifier).refresh(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (status) {
          final grantedCount = [
            status.accessibilityEnabled,
            status.usageAccessGranted,
            status.batteryOptimizationIgnored,
          ].where((x) => x).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              MobileHeroBanner(
                icon: Icons.verified_user_rounded,
                accentColor: palette.focusAccent,
                title: '$grantedCount of 3 Core Permissions Active',
                subtitle:
                    'Enable these permissions so FocusMeme can detect restricted '
                    'apps, track daily limits, and stay alive in the background.',
              ),
              const SizedBox(height: 12),
              MobileTouchCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.privacy_tip_outlined,
                          size: 18,
                          color: palette.focusAccent,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Accessibility Service Disclosure',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'FocusMeme uses the Accessibility Service API to detect '
                      'the foreground app so it can enforce your daily limits '
                      'and strict focus sessions. When enabled, window '
                      'content is inspected in memory only while a system '
                      'installer or launcher uninstall dialog is open (to '
                      'show an optional farewell meme) and is never stored '
                      'or transmitted.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              MobileTouchCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        status.accessibilityEnabled
                            ? Icons.check_circle
                            : Icons.error_outline,
                        color: status.accessibilityEnabled
                            ? palette.storageAccent
                            : palette.streakAccent,
                      ),
                      title: const Text('Accessibility Service'),
                      subtitle: const Text(
                        'Required to detect and block apps.',
                      ),
                      trailing: FilledButton(
                        onPressed: channel.openAccessibility,
                        child: Text(
                          status.accessibilityEnabled ? 'Enabled' : 'Enable',
                        ),
                      ),
                    ),
                    Divider(height: 1, color: palette.panelBorder),
                    ListTile(
                      leading: Icon(
                        status.usageAccessGranted
                            ? Icons.check_circle
                            : Icons.error_outline,
                        color: status.usageAccessGranted
                            ? palette.storageAccent
                            : palette.streakAccent,
                      ),
                      title: const Text('Usage Access'),
                      subtitle: const Text(
                        'Required to track daily app usage.',
                      ),
                      trailing: FilledButton(
                        onPressed: channel.openUsageAccess,
                        child: Text(
                          status.usageAccessGranted ? 'Enabled' : 'Enable',
                        ),
                      ),
                    ),
                    Divider(height: 1, color: palette.panelBorder),
                    ListTile(
                      leading: Icon(
                        status.batteryOptimizationIgnored
                            ? Icons.check_circle
                            : Icons.battery_alert_outlined,
                        color: status.batteryOptimizationIgnored
                            ? palette.storageAccent
                            : palette.streakAccent,
                      ),
                      title: const Text('Unrestricted Battery'),
                      subtitle: const Text(
                        'Prevents Android from killing the blocker.',
                      ),
                      trailing: FilledButton(
                        onPressed: channel.openBattery,
                        child: Text(
                          status.batteryOptimizationIgnored
                              ? 'Enabled'
                              : 'Enable',
                        ),
                      ),
                    ),
                    Divider(height: 1, color: palette.panelBorder),
                    ListTile(
                      leading: Icon(
                        Icons.phonelink_setup,
                        color: palette.focusAccent,
                      ),
                      title: const Text(
                        'OEM Autostart (Xiaomi, Oppo, Vivo, Realme)',
                      ),
                      subtitle: const Text(
                        'Allow background autostart if your phone restricts it.',
                      ),
                      trailing: FilledButton(
                        onPressed: channel.openAutostart,
                        child: const Text('Open'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => _finish(context),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // DESKTOP COMPANION ARCHITECTURE CONSOLE (>= 840px)
  // -------------------------------------------------------------------------

  Widget _buildDesktopOnboarding({
    required BuildContext context,
    required WidgetRef ref,
    required AsyncValue<BlockerStatus> statusAsync,
    required BlockerChannel channel,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: palette.desktopCanvas,
      body: Column(
        children: [
          DesktopWorkspaceHeader(
            eyebrow: 'Device Enforcement Setup',
            title: 'Android Companion & System Permissions',
            subtitle:
                'Desktop manages Pomodoro timers, rules, and Supabase meme packs; Android enforces foreground app blocking.',
            actions: [
              FilledButton.icon(
                onPressed: () => _finish(context),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back to Workspace'),
              ),
            ],
          ),
          Expanded(
            child: statusAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (status) => SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: FadeSlideIn(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!AdaptiveLayout.isNativeAndroid)
                            Container(
                              margin: const EdgeInsets.only(bottom: 22),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: palette.focusAccent.withValues(
                                  alpha: 0.10,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: palette.focusAccent.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.desktop_windows_rounded,
                                    color: palette.focusAccent,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      'Running on Desktop Workspace: OS-level Accessibility & UsageStats permissions apply on your paired Android device. Any limits and sessions you configure here sync automatically once Supabase credentials are linked.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 7,
                                child: DesktopPanel(
                                  title: 'Android Enforcement Checklist',
                                  subtitle:
                                      'Required permissions on physical Android handsets',
                                  icon: Icons.verified_user_outlined,
                                  accentColor: palette.focusAccent,
                                  padding: EdgeInsets.zero,
                                  child: Column(
                                    children: [
                                      _DesktopPermissionRow(
                                        title: 'Accessibility Service',
                                        subtitle:
                                            'Required to detect foreground package & show meme block overlay.',
                                        enabled: status.accessibilityEnabled,
                                        buttonLabel: status.accessibilityEnabled
                                            ? 'Enabled'
                                            : 'Enable',
                                        onTap: channel.openAccessibility,
                                      ),
                                      _DesktopPermissionRow(
                                        title: 'Usage Access',
                                        subtitle:
                                            'Required to compute per-app used and remaining daily minutes.',
                                        enabled: status.usageAccessGranted,
                                        buttonLabel: status.usageAccessGranted
                                            ? 'Enabled'
                                            : 'Enable',
                                        onTap: channel.openUsageAccess,
                                      ),
                                      _DesktopPermissionRow(
                                        title: 'Unrestricted Battery',
                                        subtitle:
                                            'Keeps background timer & quota watcher alive under Doze mode.',
                                        enabled:
                                            status.batteryOptimizationIgnored,
                                        buttonLabel:
                                            status.batteryOptimizationIgnored
                                            ? 'Enabled'
                                            : 'Enable',
                                        onTap: channel.openBattery,
                                      ),
                                      _DesktopPermissionRow(
                                        title:
                                            'OEM Autostart (Xiaomi, Oppo, Vivo, Realme)',
                                        subtitle:
                                            'Allows automatic service recovery after reboot on custom ROMs.',
                                        enabled: true,
                                        buttonLabel: 'Open',
                                        onTap: channel.openAutostart,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 22),
                              Expanded(
                                flex: 5,
                                child: DesktopPanel(
                                  title: 'Accessibility Service Disclosure',
                                  subtitle:
                                      'Zero-telemetry local-only inspection policy',
                                  icon: Icons.privacy_tip_outlined,
                                  accentColor: palette.storageAccent,
                                  child: Text(
                                    'FocusMeme uses the Accessibility Service API strictly on Android to detect the foreground app package so it can enforce your daily limits and strict focus sessions.\n\n'
                                    'Window content is inspected in memory only while a system installer or launcher uninstall dialog is open (to play an optional farewell meme from your local Supabase cache) and is never stored or transmitted.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.55,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopPermissionRow extends StatelessWidget {
  const _DesktopPermissionRow({
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.buttonLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool enabled;
  final String buttonLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return DesktopInteractiveRow(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          Icon(
            enabled ? Icons.check_circle_rounded : Icons.pending_outlined,
            color: enabled ? palette.storageAccent : palette.streakAccent,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: onTap, child: Text(buttonLabel)),
        ],
      ),
    );
  }
}
