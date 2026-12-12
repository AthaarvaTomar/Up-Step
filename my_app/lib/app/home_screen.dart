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
import '../supabase_options.dart';
import '../ui/adaptive/layout_breakpoints.dart';
import '../ui/desktop/desktop_components.dart';
import '../ui/mobile/mobile_components.dart';
import '../ui/motion/app_motion.dart';
import '../ui/theme/app_theme.dart';

/// Formats a duration in minutes as a compact label (e.g. `4h`, `1h 30m`, `25m`).
String formatHoursMinutes(int totalMinutes) {
  final safe = totalMinutes < 0 ? 0 : totalMinutes;
  final hours = safe ~/ 60;
  final mins = safe % 60;
  if (hours == 0) return '${mins}m';
  if (mins == 0) return '${hours}h';
  return '${hours}h ${mins}m';
}

class _HomeViewModel {
  const _HomeViewModel({
    required this.isBlockingOff,
    required this.isUsageAccessOff,
    required this.stats,
    required this.usage,
    required this.limitsByPackage,
    required this.appNames,
    required this.limitedPackages,
    required this.otherUsedPackages,
    required this.totalFocusMinutesToday,
    required this.totalBlocksToday,
  });

  final bool isBlockingOff;
  final bool isUsageAccessOff;
  final DailyStatsSummary stats;
  final NativeUsageStats usage;
  final Map<String, AppLimit> limitsByPackage;
  final Map<String, String> appNames;
  final List<String> limitedPackages;
  final List<String> otherUsedPackages;
  final int totalFocusMinutesToday;
  final int totalBlocksToday;
}

/// Home tab screen with completely separate Mobile touch feed vs Desktop
/// multi-pane telemetry dashboard architectures.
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

    final limitedPackages =
        limitsByPackage.values
            .where((l) => l.limitMinutes > 0)
            .map((l) => l.packageName)
            .toList()
          ..sort();
    final otherUsedPackages =
        <String>{
            ...usage.perAppUsageMs.keys,
            ...usage.perAppAttempts.keys,
          }.where((pkg) => !limitsByPackage.containsKey(pkg)).toList()
          ..sort();

    final totalFocusMinutesToday = stats.todayFocusMinutesBySubject.values.fold(
      0,
      (sum, v) => sum + v,
    );
    final totalBlocksToday = usage.perAppAttempts.values.fold(
      0,
      (sum, v) => sum + v,
    );

    final vm = _HomeViewModel(
      isBlockingOff: isBlockingOff,
      isUsageAccessOff: isUsageAccessOff,
      stats: stats,
      usage: usage,
      limitsByPackage: limitsByPackage,
      appNames: appNames,
      limitedPackages: limitedPackages,
      otherUsedPackages: otherUsedPackages,
      totalFocusMinutesToday: totalFocusMinutesToday,
      totalBlocksToday: totalBlocksToday,
    );

    return PlatformAdaptiveBuilder(
      mobileBuilder: (_) => _MobileHomeView(vm: vm),
      desktopBuilder: (_) => _DesktopHomeDashboard(vm: vm),
    );
  }
}

// ---------------------------------------------------------------------------
// MOBILE HANDHELD UI (< 840px)
// ---------------------------------------------------------------------------

class _MobileHomeView extends ConsumerWidget {
  const _MobileHomeView({required this.vm});

  final _HomeViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Flip Clock',
            onPressed: () => context.push('/clock'),
            icon: const Icon(Icons.nightlight_outlined),
          ),
          IconButton(
            tooltip: 'Refresh usage',
            onPressed: () => ref.invalidate(nativeUsageStatsProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (vm.isBlockingOff)
            MaterialBanner(
              leading: Icon(
                Icons.warning_amber_rounded,
                color: scheme.error,
              ),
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
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(nativeUsageStatsProvider);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                children: [
                  MobileHeroBanner(
                    icon: Icons.local_fire_department_rounded,
                    accentColor: palette.streakAccent,
                    title: '${vm.stats.streakDays} Day Focus Streak',
                    subtitle:
                        '${vm.stats.todayCompletedCount} completed • '
                        '${vm.stats.todayBrokenCount} broken today',
                    trailing: StatusPill(
                      label: formatHoursMinutes(vm.totalFocusMinutesToday),
                      icon: Icons.bolt_rounded,
                      color: palette.focusAccent,
                      compact: true,
                    ),
                    bottom: Row(
                      children: [
                        Expanded(
                          child: _MobileMiniMetricPill(
                            icon: Icons.shield_outlined,
                            label: '${vm.limitedPackages.length} active caps',
                            color: palette.focusAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MobileMiniMetricPill(
                            icon: Icons.theater_comedy_outlined,
                            label: '${vm.totalBlocksToday} meme blocks',
                            color: palette.breakAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  MobileSectionHeader(
                    title: 'App daily limits',
                    countBadge: vm.limitedPackages.isEmpty
                        ? null
                        : '${vm.limitedPackages.length}',
                    trailing: TextButton.icon(
                      onPressed: () => context.go('/limits'),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Manage'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (vm.isUsageAccessOff) ...[
                    MobileTouchCard(
                      accentBorderColor: scheme.error.withValues(alpha: 0.45),
                      child: Row(
                        children: [
                          Icon(Icons.bar_chart_rounded, color: scheme.error),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Usage Access is off',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  'Enable Usage Access so FocusMeme can calculate used and remaining time.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () => ref
                                .read(blockerChannelProvider)
                                .openUsageAccess(),
                            child: const Text('Enable'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (vm.limitedPackages.isEmpty)
                    MobileTouchCard(
                      onTap: () => context.go('/limits'),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: palette.focusAccent.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              Icons.hourglass_empty_rounded,
                              color: palette.focusAccent,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'No daily app limits set yet',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tap Limits to set a daily cap (e.g. 4h for Instagram).',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    for (final pkg in vm.limitedPackages) ...[
                      FadeSlideIn(
                        child: _MobileAppLimitUsageCard(
                          label: vm.appNames[pkg] ?? pkg,
                          limit: vm.limitsByPackage[pkg]!,
                          usageMs: vm.usage.perAppUsageMs[pkg] ?? 0,
                          attempts: vm.usage.perAppAttempts[pkg] ?? 0,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  if (vm.otherUsedPackages.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const MobileSectionHeader(title: 'Other app usage today'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final pkg in vm.otherUsedPackages)
                          Chip(
                            avatar: const Icon(Icons.apps_rounded, size: 15),
                            label: Text(
                              '${vm.appNames[pkg] ?? pkg} • '
                              '${formatHoursMinutes(((vm.usage.perAppUsageMs[pkg] ?? 0) / 60000).floor())}',
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  MobileTouchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Focus minutes today',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Icon(
                              Icons.insights_rounded,
                              size: 18,
                              color: palette.focusAccent,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (vm.stats.todayFocusMinutesBySubject.isEmpty)
                          Text(
                            'No focus minutes logged today.',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          )
                        else
                          for (final entry
                              in vm.stats.todayFocusMinutesBySubject.entries)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${entry.key}: ${formatHoursMinutes(entry.value)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: TweenAnimationBuilder<double>(
                                      tween: Tween<double>(
                                        begin: 0,
                                        end: vm.totalFocusMinutesToday > 0
                                            ? (entry.value /
                                                      vm.totalFocusMinutesToday)
                                                  .clamp(0.0, 1.0)
                                            : 0,
                                      ),
                                      duration: const Duration(
                                        milliseconds: 350,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      builder: (context, ratio, _) {
                                        return FractionallySizedBox(
                                          widthFactor: ratio.clamp(0.08, 1.0),
                                          child: Container(
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: palette.focusAccent,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const MobileSectionHeader(title: 'Recent focus sessions'),
                  const SizedBox(height: 10),
                  if (vm.stats.recentSessions.isEmpty)
                    MobileTouchCard(
                      child: Text(
                        'No focus sessions yet.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  else
                    for (final session in vm.stats.recentSessions) ...[
                      MobileTouchCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color:
                                    (session.status ==
                                                FocusSessionStatus.completed
                                            ? palette.breakAccent
                                            : scheme.error)
                                        .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                session.status == FocusSessionStatus.completed
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.cancel_outlined,
                                size: 20,
                                color:
                                    session.status ==
                                        FocusSessionStatus.completed
                                    ? palette.breakAccent
                                    : scheme.error,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    session.subject,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${formatHoursMinutes(session.focusMinutesDone)} • '
                                    '${session.status.name} • '
                                    '${DateFormat.MMMd().add_jm().format(session.startedAt.toLocal())}',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileMiniMetricPill extends StatelessWidget {
  const _MobileMiniMetricPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileAppLimitUsageCard extends StatelessWidget {
  const _MobileAppLimitUsageCard({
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
    final scheme = Theme.of(context).colorScheme;
    final palette = FocusMemePalette.of(context);
    final limitMinutes = limit.limitMinutes;
    final usedMinutes = (usageMs / 60000).floor();
    final remainingMinutes = (limitMinutes - usedMinutes).clamp(
      0,
      limitMinutes,
    );
    final progress = limitMinutes > 0
        ? (usageMs / (limitMinutes * 60000)).clamp(0.0, 1.0)
        : 0.0;
    final isExhausted = limitMinutes > 0 && remainingMinutes == 0;

    final usedLabel = formatHoursMinutes(usedMinutes);
    final leftLabel = formatHoursMinutes(remainingMinutes);
    final limitLabel = formatHoursMinutes(limitMinutes);
    final blocksLabel = attempts > 0 ? ' • $attempts blocks' : '';
    final barColor = isExhausted ? scheme.error : palette.focusAccent;

    return MobileTouchCard(
      accentBorderColor: isExhausted
          ? scheme.error.withValues(alpha: 0.45)
          : null,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label.isNotEmpty ? label[0].toUpperCase() : '?',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: barColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                'Limit: $limitLabel',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$usedLabel used$blocksLabel',
                style: const TextStyle(fontSize: 13),
              ),
              Text(
                isExhausted ? '0m left (Limit reached)' : '$leftLabel left',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: progress),
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
            builder: (context, animatedValue, _) {
              return LinearProgressIndicator(
                value: animatedValue,
                color: barColor,
                backgroundColor: barColor.withValues(alpha: 0.14),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// DESKTOP COMMAND WORKSPACE UI (>= 840px)
// ---------------------------------------------------------------------------

class _DesktopHomeDashboard extends ConsumerWidget {
  const _DesktopHomeDashboard({required this.vm});

  final _HomeViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final wide = AdaptiveLayout.isWideDesktop(context);

    return Scaffold(
      backgroundColor: palette.desktopCanvas,
      body: Column(
        children: [
          DesktopWorkspaceHeader(
            eyebrow: 'Workspace Telemetry',
            title: 'Focus & Digital Wellbeing Overview',
            subtitle:
                'Real-time Pomodoro analytics, cross-device daily quotas, and Supabase meme enforcement.',
            badges: [
              StatusPill(
                label: SupabaseOptions.isConfigured
                    ? 'Supabase Synced'
                    : 'Local Mode • Credentials Pending',
                icon: SupabaseOptions.isConfigured
                    ? Icons.cloud_done_outlined
                    : Icons.storage_rounded,
                color: SupabaseOptions.isConfigured
                    ? palette.storageAccent
                    : palette.streakAccent,
                compact: true,
              ),
            ],
            actions: [
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(nativeUsageStatsProvider),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Refresh'),
              ),
              FilledButton.icon(
                onPressed: () => context.go('/focus'),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Launch Focus Studio'),
              ),
            ],
          ),
          if (vm.isBlockingOff && AdaptiveLayout.isNativeAndroid)
            MaterialBanner(
              leading: Icon(Icons.warning_amber_rounded, color: scheme.error),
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(26),
              child: FadeSlideIn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 4-Column Desktop KPI Telemetry Strip
                    Row(
                      children: [
                        Expanded(
                          child: DesktopKpiTile(
                            label: 'Focus Streak',
                            value: '${vm.stats.streakDays} Days',
                            caption:
                                '${vm.stats.todayCompletedCount} completed • ${vm.stats.todayBrokenCount} broken today',
                            icon: Icons.local_fire_department_rounded,
                            accentColor: palette.streakAccent,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DesktopKpiTile(
                            label: 'Focus Logged Today',
                            value: formatHoursMinutes(
                              vm.totalFocusMinutesToday,
                            ),
                            caption:
                                '${vm.stats.todayFocusMinutesBySubject.length} active subjects today',
                            icon: Icons.bolt_rounded,
                            accentColor: palette.focusAccent,
                            onTap: () => context.go('/focus'),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DesktopKpiTile(
                            label: 'App Daily Limits',
                            value: '${vm.limitedPackages.length} Rules',
                            caption: 'Click to configure per-app quotas',
                            icon: Icons.policy_rounded,
                            accentColor: palette.breakAccent,
                            onTap: () => context.go('/limits'),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DesktopKpiTile(
                            label: 'Meme Interventions',
                            value: '${vm.totalBlocksToday} Blocks',
                            caption: 'Backed by Supabase memes bucket',
                            icon: Icons.perm_media_rounded,
                            accentColor: palette.storageAccent,
                            onTap: () => context.go('/settings'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    // Multi-pane Asymmetric Desktop Split Grid
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: _DesktopLimitsMatrixPanel(vm: vm),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 5,
                            child: Column(
                              children: [
                                _DesktopSubjectBreakdownPanel(vm: vm),
                                const SizedBox(height: 20),
                                _DesktopRecentSessionsLedger(vm: vm),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      _DesktopLimitsMatrixPanel(vm: vm),
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _DesktopSubjectBreakdownPanel(vm: vm),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: _DesktopRecentSessionsLedger(vm: vm),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopLimitsMatrixPanel extends StatelessWidget {
  const _DesktopLimitsMatrixPanel({required this.vm});

  final _HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = FocusMemePalette.of(context);

    return DesktopPanel(
      title: 'App daily limits',
      subtitle: 'Structured usage matrix across enforced application packages',
      icon: Icons.shield_outlined,
      accentColor: palette.focusAccent,
      padding: EdgeInsets.zero,
      trailing: OutlinedButton.icon(
        onPressed: () => context.go('/limits'),
        icon: const Icon(Icons.edit_outlined, size: 15),
        label: const Text('Manage Rules'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (vm.limitedPackages.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: palette.focusAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.add_moderator_outlined,
                      color: palette.focusAccent,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'No daily app limits set yet',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Define daily minute caps in App Rules so Android enforcement & cloud sync stay aligned.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: () => context.go('/limits'),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Create Rule'),
                  ),
                ],
              ),
            )
          else ...[
            // Desktop Table Header Row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              color: scheme.onSurface.withValues(alpha: 0.025),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text('APPLICATION', style: _headerStyle(scheme)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text('USAGE / BLOCKS', style: _headerStyle(scheme)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text('QUOTA METER', style: _headerStyle(scheme)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'REMAINING',
                      textAlign: TextAlign.right,
                      style: _headerStyle(scheme),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.panelBorder),
            for (final pkg in vm.limitedPackages)
              _DesktopLimitTableRow(
                label: vm.appNames[pkg] ?? pkg,
                packageName: pkg,
                limit: vm.limitsByPackage[pkg]!,
                usageMs: vm.usage.perAppUsageMs[pkg] ?? 0,
                attempts: vm.usage.perAppAttempts[pkg] ?? 0,
                onTap: () => context.go('/limits'),
              ),
          ],
          if (vm.otherUsedPackages.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UNRESTRICTED ACTIVITY TODAY',
                    style: _headerStyle(scheme),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final pkg in vm.otherUsedPackages)
                        StatusPill(
                          label:
                              '${vm.appNames[pkg] ?? pkg}: '
                              '${formatHoursMinutes(((vm.usage.perAppUsageMs[pkg] ?? 0) / 60000).floor())}',
                          color: scheme.secondary,
                          compact: true,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  TextStyle _headerStyle(ColorScheme scheme) => TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.9,
    color: scheme.onSurfaceVariant,
  );
}

class _DesktopLimitTableRow extends StatelessWidget {
  const _DesktopLimitTableRow({
    required this.label,
    required this.packageName,
    required this.limit,
    required this.usageMs,
    required this.attempts,
    required this.onTap,
  });

  final String label;
  final String packageName;
  final AppLimit limit;
  final int usageMs;
  final int attempts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = FocusMemePalette.of(context);
    final limitMinutes = limit.limitMinutes;
    final usedMinutes = (usageMs / 60000).floor();
    final remainingMinutes = (limitMinutes - usedMinutes).clamp(
      0,
      limitMinutes,
    );
    final progress = limitMinutes > 0
        ? (usageMs / (limitMinutes * 60000)).clamp(0.0, 1.0)
        : 0.0;
    final isExhausted = limitMinutes > 0 && remainingMinutes == 0;
    final accent = isExhausted ? scheme.error : palette.focusAccent;

    return DesktopInteractiveRow(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    label.isNotEmpty ? label[0].toUpperCase() : '?',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        'Limit: ${formatHoursMinutes(limitMinutes)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${formatHoursMinutes(usedMinutes)} used'
              '${attempts > 0 ? ' • $attempts blocks' : ''}',
              style: const TextStyle(
                fontSize: 12.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: LinearProgressIndicator(
                value: progress,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.14),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: StatusPill(
                label: isExhausted
                    ? '0m left'
                    : '${formatHoursMinutes(remainingMinutes)} left',
                color: accent,
                compact: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopSubjectBreakdownPanel extends StatelessWidget {
  const _DesktopSubjectBreakdownPanel({required this.vm});

  final _HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return DesktopPanel(
      title: 'Focus minutes today',
      subtitle: 'Distribution by study / work subject',
      icon: Icons.pie_chart_outline_rounded,
      accentColor: palette.breakAccent,
      child: vm.stats.todayFocusMinutesBySubject.isEmpty
          ? Text(
              'No focus minutes logged today.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry
                    in vm.stats.todayFocusMinutesBySubject.entries) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${entry.key}: ${formatHoursMinutes(entry.value)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        vm.totalFocusMinutesToday > 0
                            ? '${((entry.value / vm.totalFocusMinutesToday) * 100).round()}%'
                            : '0%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: vm.totalFocusMinutesToday > 0
                          ? (entry.value / vm.totalFocusMinutesToday).clamp(
                              0.0,
                              1.0,
                            )
                          : 0.0,
                      minHeight: 7,
                      color: palette.breakAccent,
                      backgroundColor: palette.breakAccent.withValues(
                        alpha: 0.14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
    );
  }
}

class _DesktopRecentSessionsLedger extends StatelessWidget {
  const _DesktopRecentSessionsLedger({required this.vm});

  final _HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return DesktopPanel(
      title: 'Recent focus sessions',
      subtitle: 'Chronological completion & quit-friction ledger',
      icon: Icons.history_rounded,
      accentColor: palette.streakAccent,
      padding: vm.stats.recentSessions.isEmpty
          ? const EdgeInsets.all(20)
          : EdgeInsets.zero,
      child: vm.stats.recentSessions.isEmpty
          ? Text(
              'No focus sessions yet.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            )
          : Column(
              children: [
                for (final session in vm.stats.recentSessions)
                  DesktopInteractiveRow(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          session.status == FocusSessionStatus.completed
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded,
                          size: 18,
                          color: session.status == FocusSessionStatus.completed
                              ? palette.storageAccent
                              : scheme.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                session.subject,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                DateFormat.MMMd().add_jm().format(
                                  session.startedAt.toLocal(),
                                ),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        StatusPill(
                          label:
                              '${formatHoursMinutes(session.focusMinutesDone)} • ${session.status.name}',
                          color: session.status == FocusSessionStatus.completed
                              ? palette.storageAccent
                              : scheme.error,
                          compact: true,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
