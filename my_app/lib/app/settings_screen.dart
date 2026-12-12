import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth_providers.dart';
import '../data/meme_manifest.dart';
import '../features/memes/meme_sync_service.dart';
import '../features/memes/settings_providers.dart';
import '../supabase_options.dart';
import '../ui/adaptive/layout_breakpoints.dart';
import '../ui/desktop/desktop_components.dart';
import '../ui/mobile/mobile_components.dart';
import '../ui/motion/app_motion.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/theme_provider.dart';

class _MemeBucketSectionSpec {
  const _MemeBucketSectionSpec({
    required this.key,
    required this.title,
    required this.trigger,
    required this.icon,
    required this.priority,
  });

  final String key;
  final String title;
  final String trigger;
  final IconData icon;
  final int priority;
}

const List<_MemeBucketSectionSpec> _memeSections = <_MemeBucketSectionSpec>[
  _MemeBucketSectionSpec(
    key: MemeSection.uninstallAttempt,
    title: 'Uninstall Farewell',
    trigger: 'System package uninstaller dialog',
    icon: Icons.sentiment_very_dissatisfied_rounded,
    priority: 1,
  ),
  _MemeBucketSectionSpec(
    key: MemeSection.repeatOffender,
    title: 'Repeat Offender',
    trigger: 'Multiple block attempts in same day',
    icon: Icons.gavel_rounded,
    priority: 2,
  ),
  _MemeBucketSectionSpec(
    key: MemeSection.strictSession,
    title: 'Strict Session',
    trigger: 'Active deep-work enforcement window',
    icon: Icons.lock_clock_rounded,
    priority: 3,
  ),
  _MemeBucketSectionSpec(
    key: MemeSection.lateNight,
    title: 'Late Night Guard',
    trigger: 'Late-night doomscrolling hours',
    icon: Icons.nights_stay_rounded,
    priority: 4,
  ),
  _MemeBucketSectionSpec(
    key: MemeSection.limitHit,
    title: 'Daily Limit Hit',
    trigger: 'App daily minute quota exhausted',
    icon: Icons.hourglass_disabled_rounded,
    priority: 5,
  ),
  _MemeBucketSectionSpec(
    key: MemeSection.general,
    title: 'General Fallback',
    trigger: 'Default meme pool across events',
    icon: Icons.theater_comedy_rounded,
    priority: 6,
  ),
];

/// Settings & Supabase Meme Storage Vault screen with separate Mobile vs Desktop
/// component architectures.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<void>>(googleLinkProvider, (previous, next) {
      if (next.hasError && next.error != previous?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google link failed: ${next.error}')),
        );
      }
    });

    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final user = ref.watch(authUserProvider).value;
    final linkState = ref.watch(googleLinkProvider);
    final isLinked = user != null && !user.isAnonymous;
    final themeSettings = ref.watch(appThemeSettingsProvider);

    return PlatformAdaptiveBuilder(
      mobileBuilder: (_) => _MobileSettingsView(
        settings: settings,
        notifier: notifier,
        isLinked: isLinked,
        userEmail: user?.email,
        isLinking: linkState.isLoading,
        themeSettings: themeSettings,
        onLinkGoogle: () =>
            ref.read(googleLinkProvider.notifier).linkWithGoogle(),
      ),
      desktopBuilder: (_) => _DesktopSettingsWorkspace(
        settings: settings,
        notifier: notifier,
        isLinked: isLinked,
        userEmail: user?.email,
        isLinking: linkState.isLoading,
        themeSettings: themeSettings,
        onLinkGoogle: () =>
            ref.read(googleLinkProvider.notifier).linkWithGoogle(),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// MOBILE HANDHELD UI (< 840px)
// ---------------------------------------------------------------------------

class _MobileSettingsView extends ConsumerWidget {
  const _MobileSettingsView({
    required this.settings,
    required this.notifier,
    required this.isLinked,
    required this.userEmail,
    required this.isLinking,
    required this.themeSettings,
    required this.onLinkGoogle,
  });

  final SettingsState settings;
  final SettingsNotifier notifier;
  final bool isLinked;
  final String? userEmail;
  final bool isLinking;
  final AppThemeSettings themeSettings;
  final VoidCallback onLinkGoogle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final supabaseConfigured = SupabaseOptions.isConfigured;
    final cacheRatio = (settings.cacheSizeBytes / defaultMaxMemeCacheBytes)
        .clamp(0.0, 1.0);
    final cacheSummary =
        '${formatMemeCacheSize(settings.cacheSizeBytes)} / 100 MB'
        '${settings.lastSyncMessage != null ? '\n${settings.lastSyncMessage}' : ''}';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Core System & Account Group
          MobileTouchCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.verified_user_outlined,
                    color: palette.focusAccent,
                  ),
                  title: const Text('Permissions & setup'),
                  subtitle: const Text(
                    'Accessibility, Usage Access, Battery, and OEM Autostart',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/onboarding'),
                ),
                Divider(height: 1, color: palette.panelBorder),
                ListTile(
                  leading: Icon(
                    Icons.account_circle_outlined,
                    color: palette.breakAccent,
                  ),
                  title: Text(
                    isLinked ? 'Google account linked' : 'Link Google account',
                  ),
                  subtitle: Text(
                    isLinked
                        ? (userEmail ?? 'Backup active across reinstalls')
                        : 'Save your limits and stats across reinstalls',
                  ),
                  trailing: isLinked
                      ? Icon(Icons.check_circle, color: palette.storageAccent)
                      : FilledButton(
                          onPressed: isLinking ? null : onLinkGoogle,
                          child: Text(isLinking ? 'Linking...' : 'Link'),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Supabase Meme Storage & Sync Group (compact above-the-fold layout)
          MobileTouchCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.storage_outlined,
                    color: palette.storageAccent,
                  ),
                  title: const Text('Meme cache'),
                  subtitle: Text(cacheSummary),
                  trailing: FilledButton(
                    onPressed: settings.isSyncing ? null : notifier.syncNow,
                    child: Text(settings.isSyncing ? 'Syncing...' : 'Sync now'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: cacheRatio,
                          minHeight: 6,
                          color: palette.storageAccent,
                          backgroundColor: palette.storageAccent.withValues(
                            alpha: 0.14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            supabaseConfigured
                                ? Icons.cloud_done_outlined
                                : Icons.info_outline_rounded,
                            size: 14,
                            color: supabaseConfigured
                                ? palette.storageAccent
                                : palette.streakAccent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              supabaseConfigured
                                  ? 'Supabase Storage bucket "${SupabaseOptions.memesBucket}" connected'
                                  : 'Supabase "${SupabaseOptions.memesBucket}" bucket ready • Add DB credentials later',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.panelBorder),
                SwitchListTile(
                  dense: true,
                  title: const Text('Wi-Fi only meme sync'),
                  subtitle: const Text('Download new memes only when on Wi-Fi'),
                  value: settings.wifiOnlySync,
                  onChanged: notifier.setWifiOnlySync,
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Uninstall farewell meme'),
                  subtitle: const Text(
                    'Play a short meme over the system uninstall dialog',
                  ),
                  value: settings.farewellMemeOn,
                  onChanged: notifier.setFarewellMemeOn,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Material UI Appearance Card
          MobileTouchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Appearance & Material UI Theme',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_outlined, size: 17),
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined, size: 17),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined, size: 17),
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {themeSettings.themeMode},
                    onSelectionChanged: (s) => ref
                        .read(appThemeSettingsProvider.notifier)
                        .setThemeMode(s.first),
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pure Black AMOLED Dark'),
                  subtitle: const Text('True #000000 surfaces in dark mode'),
                  value: themeSettings.amoledDark,
                  onChanged: (v) => ref
                      .read(appThemeSettingsProvider.notifier)
                      .setAmoledDark(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Sectioned Meme Bucket Chips
          MobileTouchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Supabase Meme Storage Sections',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Priority folders inside bucket "${SupabaseOptions.memesBucket}/<section>/"',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sec in _memeSections)
                      StatusPill(
                        icon: sec.icon,
                        label:
                            '${sec.title} (${settings.sectionFileCounts[sec.key] ?? 0})',
                        color: palette.focusAccent,
                        compact: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// DESKTOP PREFERENCES & SUPABASE MEME VAULT CONSOLE (>= 840px)
// ---------------------------------------------------------------------------

class _DesktopSettingsWorkspace extends ConsumerWidget {
  const _DesktopSettingsWorkspace({
    required this.settings,
    required this.notifier,
    required this.isLinked,
    required this.userEmail,
    required this.isLinking,
    required this.themeSettings,
    required this.onLinkGoogle,
  });

  final SettingsState settings;
  final SettingsNotifier notifier;
  final bool isLinked;
  final String? userEmail;
  final bool isLinking;
  final AppThemeSettings themeSettings;
  final VoidCallback onLinkGoogle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final supabaseConfigured = SupabaseOptions.isConfigured;
    final cacheRatio = (settings.cacheSizeBytes / defaultMaxMemeCacheBytes)
        .clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: palette.desktopCanvas,
      body: Column(
        children: [
          DesktopWorkspaceHeader(
            eyebrow: 'Storage & Configuration',
            title: 'Supabase Meme Vault & Preferences',
            subtitle:
                'Manage sectioned Supabase Storage meme packs, Material UI theming, and cross-device identity.',
            badges: [
              StatusPill(
                label: 'Bucket: ${SupabaseOptions.memesBucket}',
                icon: Icons.inventory_2_outlined,
                color: palette.storageAccent,
                compact: true,
              ),
              StatusPill(
                label: supabaseConfigured
                    ? 'Credentials Active'
                    : 'Credentials Pending (Offline Ready)',
                icon: supabaseConfigured
                    ? Icons.verified_outlined
                    : Icons.pending_outlined,
                color: supabaseConfigured
                    ? palette.storageAccent
                    : palette.streakAccent,
                compact: true,
              ),
            ],
            actions: [
              OutlinedButton.icon(
                onPressed: () => context.push('/onboarding'),
                icon: const Icon(Icons.verified_user_outlined, size: 17),
                label: const Text('Permissions & setup'),
              ),
              FilledButton.icon(
                onPressed: settings.isSyncing ? null : notifier.syncNow,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(settings.isSyncing ? 'Syncing...' : 'Sync now'),
              ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(26),
              child: FadeSlideIn(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // LEFT COLUMN: Supabase Meme Storage Console
                    Expanded(
                      flex: 7,
                      child: Column(
                        children: [
                          DesktopPanel(
                            title: 'Supabase Meme Storage Console',
                            subtitle:
                                'Local 100 MB sectioned cache mirrored from public.meme_manifest & Storage bucket "${SupabaseOptions.memesBucket}"',
                            icon: Icons.cloud_sync_outlined,
                            accentColor: palette.storageAccent,
                            trailing: StatusPill(
                              label:
                                  '${formatMemeCacheSize(settings.cacheSizeBytes)} / 100 MB',
                              color: palette.storageAccent,
                              compact: true,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!supabaseConfigured)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 16),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: palette.streakAccent.withValues(
                                        alpha: 0.10,
                                      ),
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: palette.streakAccent.withValues(
                                          alpha: 0.32,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.key_outlined,
                                          size: 18,
                                          color: palette.streakAccent,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Database credentials deferred: running safely in local stub mode. '
                                            'When ready, set SUPABASE_URL and SUPABASE_ANON_KEY in lib/supabase_options.dart '
                                            'to activate live downloads from the "${SupabaseOptions.memesBucket}" Storage bucket.',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              height: 1.45,
                                              color: scheme.onSurface,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Local Cache Allocation',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      '${(cacheRatio * 100).toStringAsFixed(1)}% of 100 MB cap',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.onSurfaceVariant,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: cacheRatio,
                                  minHeight: 9,
                                  color: palette.storageAccent,
                                  backgroundColor: palette.storageAccent
                                      .withValues(alpha: 0.14),
                                ),
                                if (settings.lastSyncMessage != null) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    settings.lastSyncMessage!,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: palette.storageAccent,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 20),
                                Text(
                                  'PRIORITY MEME BUCKET FOLDERS',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.9,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final twoCols = constraints.maxWidth >= 460;
                                    final cardWidth = twoCols
                                        ? (constraints.maxWidth - 12) / 2
                                        : constraints.maxWidth;
                                    return Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: [
                                        for (final sec in _memeSections)
                                          SizedBox(
                                            width: cardWidth,
                                            child: _DesktopMemeSectionTile(
                                              spec: sec,
                                              cachedCount:
                                                  settings.sectionFileCounts[sec
                                                      .key] ??
                                                  0,
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 22),
                    // RIGHT COLUMN: Material UI Theme, Sync Toggles & Account
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          DesktopPanel(
                            title: 'Material UI Appearance',
                            subtitle:
                                'Dynamic light, dark, and pure-black OLED surfaces',
                            icon: Icons.palette_outlined,
                            accentColor: palette.focusAccent,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SegmentedButton<ThemeMode>(
                                  segments: const [
                                    ButtonSegment(
                                      value: ThemeMode.system,
                                      icon: Icon(
                                        Icons.brightness_auto_outlined,
                                        size: 17,
                                      ),
                                      label: Text('System'),
                                    ),
                                    ButtonSegment(
                                      value: ThemeMode.light,
                                      icon: Icon(
                                        Icons.light_mode_outlined,
                                        size: 17,
                                      ),
                                      label: Text('Light'),
                                    ),
                                    ButtonSegment(
                                      value: ThemeMode.dark,
                                      icon: Icon(
                                        Icons.dark_mode_outlined,
                                        size: 17,
                                      ),
                                      label: Text('Dark'),
                                    ),
                                  ],
                                  selected: {themeSettings.themeMode},
                                  onSelectionChanged: (s) => ref
                                      .read(appThemeSettingsProvider.notifier)
                                      .setThemeMode(s.first),
                                ),
                                const SizedBox(height: 12),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text(
                                    'Pure Black AMOLED Canvas',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Zero-luminance dark mode background',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  value: themeSettings.amoledDark,
                                  onChanged: (v) => ref
                                      .read(appThemeSettingsProvider.notifier)
                                      .setAmoledDark(v),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          DesktopPanel(
                            title: 'Sync & Enforcement Behavior',
                            subtitle: 'Bandwidth & Android overlay triggers',
                            icon: Icons.tune_rounded,
                            accentColor: palette.breakAccent,
                            child: Column(
                              children: [
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text(
                                    'Wi-Fi only meme sync',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Download new memes only when on Wi-Fi',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  value: settings.wifiOnlySync,
                                  onChanged: notifier.setWifiOnlySync,
                                ),
                                Divider(color: palette.panelBorder),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text(
                                    'Uninstall farewell meme',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Play a short meme over the system uninstall dialog',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  value: settings.farewellMemeOn,
                                  onChanged: notifier.setFarewellMemeOn,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          DesktopPanel(
                            title: 'Cloud Identity Backup',
                            subtitle:
                                'Link Google OAuth to persist UUID across reinstalls',
                            icon: Icons.account_circle_outlined,
                            accentColor: palette.streakAccent,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isLinked
                                            ? 'Google account linked'
                                            : 'Link Google account',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        isLinked
                                            ? (userEmail ??
                                                  'Backup active across reinstalls')
                                            : 'Save your limits and stats across reinstalls',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (isLinked)
                                  StatusPill(
                                    label: 'Linked',
                                    icon: Icons.check_circle_outline,
                                    color: palette.storageAccent,
                                  )
                                else
                                  FilledButton(
                                    onPressed: isLinking ? null : onLinkGoogle,
                                    child: Text(
                                      isLinking ? 'Linking...' : 'Link',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _DesktopMemeSectionTile extends StatelessWidget {
  const _DesktopMemeSectionTile({
    required this.spec,
    required this.cachedCount,
  });

  final _MemeBucketSectionSpec spec;
  final int cachedCount;

  @override
  Widget build(BuildContext context) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return DesktopHoverRegion(
      builder: (context, isHovered) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: palette.desktopCanvas,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isHovered
                  ? palette.focusAccent.withValues(alpha: 0.5)
                  : palette.panelBorder,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.focusAccent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(spec.icon, size: 17, color: palette.focusAccent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            spec.title,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        Text(
                          '#${spec.priority}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: palette.focusAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${SupabaseOptions.memesBucket}/${spec.key}/',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${spec.trigger} • $cachedCount cached',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
