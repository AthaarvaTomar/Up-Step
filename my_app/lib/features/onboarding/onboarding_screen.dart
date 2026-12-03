import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../limits/limits_providers.dart';
import 'permissions_provider.dart';

/// Basic stock Material 3 Onboarding & Permissions screen (M3).
///
/// Shows one [ListTile] per required/recommended Android permission and
/// refreshes automatically when the user returns from system Settings.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(permissionStatusProvider);
    final channel = ref.read(blockerChannelProvider);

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
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Enable these permissions so FocusMeme can detect restricted '
                'apps, track daily limits, and stay alive in the background.',
              ),
              const SizedBox(height: 12),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Accessibility Service Disclosure',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'FocusMeme uses the Accessibility Service API to detect '
                        'the foreground app so it can enforce your daily limits '
                        'and strict focus sessions. When enabled, window '
                        'content is inspected in memory only while a system '
                        'installer or launcher uninstall dialog is open (to '
                        'show an optional farewell meme) and is never stored '
                        'or transmitted.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        status.accessibilityEnabled
                            ? Icons.check_circle
                            : Icons.error_outline,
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
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        status.usageAccessGranted
                            ? Icons.check_circle
                            : Icons.error_outline,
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
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        status.batteryOptimizationIgnored
                            ? Icons.check_circle
                            : Icons.battery_alert_outlined,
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
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.phonelink_setup),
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
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }
}
