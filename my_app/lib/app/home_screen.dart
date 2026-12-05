import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_limit.dart';
import '../data/focus_session.dart';
import '../features/limits/limits_providers.dart';
import '../features/onboarding/permissions_provider.dart';
import '../features/stats/stats_providers.dart';
import '../native/blocker_models.dart';
import '../native/installed_app.dart';

/// Formats a duration in minutes as a compact label (e.g. `4h`, `1h 30m`, `25m`).
String formatHoursMinutes(int totalMinutes) {
  final safe = totalMinutes < 0 ? 0 : totalMinutes;
  final hours = safe ~/ 60;
  final mins = safe % 60;
  if (hours == 0) return '${mins}m';
  if (mins == 0) return '${hours}h';
  return '${hours}h ${mins}m';
}

/// Home tab screen showing current focus streak and per-app daily limit
/// usage + remaining ("left") bars.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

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

    // Show all apps that have a configured daily limit first, followed by any
    // other apps with recorded usage today.
    final limitedPackages = limitsByPackage.values
        .where((l) => l.limitMinutes > 0)
        .map((l) => l.packageName)
        .toList()
      ..sort();
    final otherUsedPackages = <String>{
      ...usage.perAppUsageMs.keys,
      ...usage.perAppAttempts.keys,
    }.where((pkg) => !limitsByPackage.containsKey(pkg)).toList()..sort();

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
                'Blocking is off. Enable Accessibility so FocusMeme can enforce app limits.',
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
                    title: Text('${stats.streakDays} Day Focus Streak'),
                    subtitle: Text(
                      '${stats.todayCompletedCount} completed • '
                      '${stats.todayBrokenCount} broken today',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'App daily limits',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    TextButton(
                      onPressed: () => context.go('/limits'),
                      child: const Text('Manage'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (isUsageAccessOff) ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.bar_chart_outlined),
                      title: const Text('Usage Access is off'),
                      subtitle: const Text(
                        'Enable Usage Access so FocusMeme can calculate used and remaining time.',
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
                if (limitedPackages.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.hourglass_empty_outlined),
                      title: const Text('No daily app limits set yet'),
                      subtitle: const Text(
                        'Tap Limits to set a daily cap (e.g. 4h for Instagram).',
                      ),
                      onTap: () => context.go('/limits'),
                    ),
                  )
                else
                  for (final pkg in limitedPackages) ...[
                    _AppLimitUsageCard(
                      label: appNames[pkg] ?? pkg,
                      limit: limitsByPackage[pkg]!,
                      usageMs: usage.perAppUsageMs[pkg] ?? 0,
                      attempts: usage.perAppAttempts[pkg] ?? 0,
                    ),
                    const SizedBox(height: 8),
                  ],
                if (otherUsedPackages.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Other app usage today',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final pkg in otherUsedPackages) ...[
                    Card(
                      child: ListTile(
                        dense: true,
                        title: Text(appNames[pkg] ?? pkg),
                        trailing: Text(
                          formatHoursMinutes(
                            ((usage.perAppUsageMs[pkg] ?? 0) / 60000).floor(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ],
                const SizedBox(height: 16),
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
                              child: Text(
                                '${entry.key}: ${formatHoursMinutes(entry.value)}',
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Recent focus sessions',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (stats.recentSessions.isEmpty)
                  const Text('No focus sessions yet.')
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
                        '${formatHoursMinutes(session.focusMinutesDone)} • '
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

class _AppLimitUsageCard extends StatelessWidget {
  const _AppLimitUsageCard({
    required this.label,
    required this.limit,
    required this.usageMs,
    required this.attempts,
  });

  final String label;
  final AppLimit limit;
  final int usageMs;
  final int attempts;

  @override
  Widget build(BuildContext context) {
    final limitMinutes = limit.limitMinutes;
    final usedMinutes = (usageMs / 60000).floor();
    final remainingMinutes = (limitMinutes - usedMinutes).clamp(0, limitMinutes);
    final progress = limitMinutes > 0
        ? (usageMs / (limitMinutes * 60000)).clamp(0.0, 1.0)
        : 0.0;
    final isExhausted = limitMinutes > 0 && remainingMinutes == 0;

    final usedLabel = formatHoursMinutes(usedMinutes);
    final leftLabel = formatHoursMinutes(remainingMinutes);
    final limitLabel = formatHoursMinutes(limitMinutes);
    final blocksLabel = attempts > 0 ? ' • $attempts blocks' : '';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(
                  'Limit: $limitLabel',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('$usedLabel used$blocksLabel'),
                Text(
                  isExhausted ? '0m left (Limit reached)' : '$leftLabel left',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isExhausted
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              color: isExhausted
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}
