import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/focus_session.dart';
import '../features/limits/limits_providers.dart';
import '../features/onboarding/permissions_provider.dart';
import '../features/stats/stats_providers.dart';
import '../native/blocker_models.dart';
import '../native/installed_app.dart';

/// Home tab screen (M3 "Blocking is off" banner; M7 daily usage, streak, and
/// recent sessions).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _formatMinutes(int ms) {
    final mins = (ms / 60000).floor();
    return '$mins min';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBlockingOff = ref.watch(isBlockingOffProvider);
    final permStatus = ref.watch(permissionStatusProvider).value;
    final isUsageAccessOff =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        permStatus != null &&
        !permStatus.usageAccessGranted;
    final stats = ref.watch(dailyStatsProvider);
    final usageAsync = ref.watch(nativeUsageStatsProvider);
    final limitsByPackage = ref.watch(limitsByPackageProvider);
    final installedApps =
        ref.watch(installedAppsProvider).value ?? const <InstalledApp>[];

    final appNames = <String, String>{
      for (final app in installedApps) app.packageName: app.name,
    };

    final usage = usageAsync.value ?? const NativeUsageStats.empty();
    final trackedPackages = <String>{
      ...limitsByPackage.keys,
      ...usage.perAppUsageMs.keys,
      ...usage.perAppAttempts.keys,
    }.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
        actions: [
          IconButton(
            tooltip: 'Refresh usage',
            onPressed: () => ref.invalidate(nativeUsageStatsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (isBlockingOff)
            MaterialBanner(
              leading: const Icon(Icons.warning_amber_rounded),
              content: const Text(
                'Blocking is off. Enable Accessibility so FocusMeme can block apps.',
              ),
              actions: [
                TextButton(
                  onPressed: () => context.push('/onboarding'),
                  child: const Text('Setup'),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(blockerChannelProvider).openAccessibility(),
                  child: const Text('Enable'),
                ),
              ],
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.local_fire_department_outlined),
                    title: Text('${stats.streakDays}'),
                    subtitle: Text(
                      'Day streak • ${stats.todayCompletedCount} completed, '
                      '${stats.todayBrokenCount} broken today',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Focus minutes today',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        if (stats.todayFocusMinutesBySubject.isEmpty)
                          const Text('No focus minutes logged today.')
                        else
                          for (final entry
                              in stats.todayFocusMinutesBySubject.entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text('${entry.key}: ${entry.value} min'),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Today\'s app usage',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (isUsageAccessOff) ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.bar_chart_outlined),
                      title: const Text('Usage Access is off'),
                      subtitle: const Text(
                        'Enable Usage Access so FocusMeme can read today\'s app screen time.',
                      ),
                      trailing: FilledButton(
                        onPressed: () =>
                            ref.read(blockerChannelProvider).openUsageAccess(),
                        child: const Text('Enable'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (trackedPackages.isEmpty)
                  const Text('No app usage or limits recorded today.')
                else
                  for (final pkg in trackedPackages) ...[
                    _UsageRow(
                      label: appNames[pkg] ?? pkg,
                      usageMs: usage.perAppUsageMs[pkg] ?? 0,
                      attempts: usage.perAppAttempts[pkg] ?? 0,
                      limitMinutes: limitsByPackage[pkg]?.limitMinutes ?? 0,
                      formatMinutes: _formatMinutes,
                    ),
                    const SizedBox(height: 8),
                  ],
                const SizedBox(height: 16),
                Text(
                  'Recent sessions',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (stats.recentSessions.isEmpty)
                  const Text('No study sessions yet.')
                else
                  for (final session in stats.recentSessions)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        session.status == FocusSessionStatus.completed
                            ? Icons.check_circle_outline
                            : Icons.cancel_outlined,
                      ),
                      title: Text(session.subject),
                      subtitle: Text(
                        '${session.focusMinutesDone} min • '
                        '${session.status.name} • '
                        '${DateFormat.MMMd().add_jm().format(session.startedAt.toLocal())}',
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.label,
    required this.usageMs,
    required this.attempts,
    required this.limitMinutes,
    required this.formatMinutes,
  });

  final String label;
  final int usageMs;
  final int attempts;
  final int limitMinutes;
  final String Function(int ms) formatMinutes;

  @override
  Widget build(BuildContext context) {
    final usedText = formatMinutes(usageMs);
    final limitText = limitMinutes > 0 ? ' / $limitMinutes min' : '';
    final blocksText = attempts > 0 ? ' • $attempts blocks' : '';
    final progress = limitMinutes > 0
        ? (usageMs / (limitMinutes * 60000)).clamp(0.0, 1.0)
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text('$usedText$limitText$blocksText'),
            if (progress != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress),
            ],
          ],
        ),
      ),
    );
  }
}
