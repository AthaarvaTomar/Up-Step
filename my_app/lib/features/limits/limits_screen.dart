import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_screen.dart';
import '../../data/app_limit.dart';
import '../../native/installed_app.dart';
import '../../ui/adaptive/layout_breakpoints.dart';
import '../../ui/desktop/desktop_components.dart';
import '../../ui/mobile/mobile_components.dart';
import '../../ui/motion/app_motion.dart';
import '../../ui/theme/app_theme.dart';
import 'limits_providers.dart';
import 'limits_stream_provider.dart';

/// Per-app daily usage limits screen with separate Mobile vs Desktop UX:
/// - **Mobile (`< 840px`):** Tactile card feed with app monograms, pending-tomorrow
///   badges, thumb-zone FAB, and modal editor dialog.
/// - **Desktop (`>= 840px`):** Master-Detail Split Workspace featuring a searchable
///   multi-column rules table on the left and a persistent inline rule composer
///   & Raise-Tomorrow policy inspector on the right.
class LimitsScreen extends ConsumerStatefulWidget {
  const LimitsScreen({super.key});

  @override
  ConsumerState<LimitsScreen> createState() => _LimitsScreenState();
}

class _LimitsScreenState extends ConsumerState<LimitsScreen> {
  final TextEditingController _desktopSearchController =
      TextEditingController();
  AppLimit? _desktopEditingTarget;

  @override
  void dispose() {
    _desktopSearchController.dispose();
    super.dispose();
  }

  String _formatSubtitle(AppLimit limit) {
    final summary = limit.limitMinutes > 0
        ? '${formatHoursMinutes(limit.limitMinutes)} / day'
        : 'No daily limit set';
    final hasPending =
        limit.pendingRemove == true || limit.pendingMinutes != null;
    if (hasPending) {
      return '$summary • Pending change, applies tomorrow\n${limit.packageName}';
    }
    return '$summary\n${limit.packageName}';
  }

  Future<void> _openMobileEditor(
    BuildContext context, {
    AppLimit? existing,
    required List<InstalledApp> installedApps,
    required Set<String> existingPackages,
  }) async {
    final availableApps = installedApps
        .where((app) => !existingPackages.contains(app.packageName))
        .toList(growable: false);

    final result = await showDialog<AppLimit>(
      context: context,
      builder: (context) => _LimitEditorDialog(
        existing: existing,
        availableApps: availableApps,
      ),
    );

    if (result == null) return;

    final notifier = ref.read(limitsActionsProvider.notifier);
    if (existing == null) {
      await notifier.addLimit(result);
    } else {
      await notifier.updateLimit(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<void>>(limitsActionsProvider, (previous, next) {
      if (next.hasError && next.error != previous?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save limit: ${next.error}')),
        );
      }
    });

    final limitsAsync = ref.watch(limitsStreamProvider);
    final localLimits =
        ref.watch(localLimitsStreamProvider).value ?? const <AppLimit>[];
    final installedApps =
        ref.watch(installedAppsProvider).value ?? const <InstalledApp>[];
    final actionsState = ref.watch(limitsActionsProvider);

    final appNames = <String, String>{
      for (final app in installedApps) app.packageName: app.name,
    };

    final effectiveLimits = limitsAsync.hasValue
        ? (limitsAsync.value!.isNotEmpty ? limitsAsync.value! : localLimits)
        : localLimits;

    return PlatformAdaptiveBuilder(
      mobileBuilder: (_) => _buildMobileLimits(
        context: context,
        limitsAsync: limitsAsync,
        effectiveLimits: effectiveLimits,
        installedApps: installedApps,
        appNames: appNames,
        actionsState: actionsState,
      ),
      desktopBuilder: (_) => _buildDesktopWorkspace(
        context: context,
        limitsAsync: limitsAsync,
        effectiveLimits: effectiveLimits,
        installedApps: installedApps,
        appNames: appNames,
        actionsState: actionsState,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // MOBILE HANDHELD UI (< 840px)
  // -------------------------------------------------------------------------

  Widget _buildMobileLimits({
    required BuildContext context,
    required AsyncValue<List<AppLimit>> limitsAsync,
    required List<AppLimit> effectiveLimits,
    required List<InstalledApp> installedApps,
    required Map<String, String> appNames,
    required AsyncValue<void> actionsState,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final existingPackages = effectiveLimits.map((l) => l.packageName).toSet();

    return Scaffold(
      appBar: AppBar(title: const Text('App Limits')),
      body: Column(
        children: [
          if (limitsAsync.hasError)
            MaterialBanner(
              leading: const Icon(Icons.cloud_off_outlined),
              content: Text('Cloud sync unavailable: ${limitsAsync.error}'),
              actions: [
                TextButton(
                  onPressed: () => ref.invalidate(limitsStreamProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          Expanded(
            child: limitsAsync.isLoading && effectiveLimits.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : effectiveLimits.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: MobileTouchCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: palette.focusAccent.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                Icons.shield_outlined,
                                color: palette.focusAccent,
                                size: 28,
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'No app limits yet. Tap + to add one.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Lowering a limit applies right away; raising or deleting takes effect tomorrow at midnight.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                    itemCount: effectiveLimits.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final limit = effectiveLimits[index];
                      final title =
                          appNames[limit.packageName] ?? limit.packageName;
                      final hasPending =
                          limit.pendingRemove == true ||
                          limit.pendingMinutes != null;
                      final accent = hasPending
                          ? palette.streakAccent
                          : palette.focusAccent;

                      return FadeSlideIn(
                        child: MobileTouchCard(
                          accentBorderColor: hasPending
                              ? palette.streakAccent.withValues(alpha: 0.45)
                              : null,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          onTap: actionsState.isLoading
                              ? null
                              : () => _openMobileEditor(
                                  context,
                                  existing: limit,
                                  installedApps: installedApps,
                                  existingPackages: existingPackages,
                                ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  title.isNotEmpty
                                      ? title[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                    fontSize: 16,
                                  ),
                                ),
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
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _formatSubtitle(limit),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete limit',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: actionsState.isLoading
                                    ? null
                                    : () => ref
                                          .read(limitsActionsProvider.notifier)
                                          .deleteLimit(limit.packageName),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add limit',
        onPressed: actionsState.isLoading
            ? null
            : () => _openMobileEditor(
                context,
                installedApps: installedApps,
                existingPackages: existingPackages,
              ),
        child: const Icon(Icons.add),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // DESKTOP MASTER-DETAIL WORKSPACE (>= 840px)
  // -------------------------------------------------------------------------

  Widget _buildDesktopWorkspace({
    required BuildContext context,
    required AsyncValue<List<AppLimit>> limitsAsync,
    required List<AppLimit> effectiveLimits,
    required List<InstalledApp> installedApps,
    required Map<String, String> appNames,
    required AsyncValue<void> actionsState,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final query = _desktopSearchController.text.trim().toLowerCase();

    final filtered = effectiveLimits.where((l) {
      if (query.isEmpty) return true;
      final label = (appNames[l.packageName] ?? l.packageName).toLowerCase();
      return label.contains(query) ||
          l.packageName.toLowerCase().contains(query);
    }).toList();

    final pendingCount = effectiveLimits
        .where((l) => l.pendingRemove == true || l.pendingMinutes != null)
        .length;

    return Scaffold(
      backgroundColor: palette.desktopCanvas,
      body: Column(
        children: [
          DesktopWorkspaceHeader(
            eyebrow: 'Quota Enforcement',
            title: 'Application Daily Rules',
            subtitle:
                'Manage cross-device package caps. Tightening applies immediately; loosening queues for midnight.',
            badges: [
              StatusPill(
                label: '${effectiveLimits.length} Active Rules',
                icon: Icons.policy_rounded,
                color: palette.focusAccent,
                compact: true,
              ),
              if (pendingCount > 0)
                StatusPill(
                  label: '$pendingCount Pending Tomorrow',
                  icon: Icons.schedule_rounded,
                  color: palette.streakAccent,
                  compact: true,
                ),
            ],
            actions: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _desktopSearchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Filter rules',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () => setState(() => _desktopEditingTarget = null),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Rule'),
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
                    // LEFT PANE: Structured Desktop Rules Table
                    Expanded(
                      flex: 7,
                      child: DesktopPanel(
                        title: 'Enforced Application Matrix',
                        subtitle:
                            'Select any row to inspect or adjust its quota in the side composer',
                        icon: Icons.table_chart_outlined,
                        accentColor: palette.focusAccent,
                        padding: EdgeInsets.zero,
                        child: filtered.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(32),
                                child: Center(
                                  child: Text(
                                    effectiveLimits.isEmpty
                                        ? 'No app limits yet. Use the Rule Composer on the right to add one.'
                                        : 'No rules match "$query".',
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 10,
                                    ),
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.025,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          flex: 4,
                                          child: Text(
                                            'APPLICATION',
                                            style: _colStyle(scheme),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            'DAILY CAP',
                                            style: _colStyle(scheme),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 4,
                                          child: Text(
                                            'STATUS',
                                            style: _colStyle(scheme),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 104,
                                          child: Text(
                                            'ACTIONS',
                                            textAlign: TextAlign.right,
                                            style: _colStyle(scheme),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(
                                    height: 1,
                                    color: palette.panelBorder,
                                  ),
                                  for (final limit in filtered)
                                    _buildDesktopRuleRow(
                                      context: context,
                                      limit: limit,
                                      title:
                                          appNames[limit.packageName] ??
                                          _friendlyDesktopPackageLabel(
                                            limit.packageName,
                                          ),
                                      actionsState: actionsState,
                                    ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(width: 22),
                    // RIGHT PANE: Persistent Inline Desktop Rule Composer
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          _DesktopInlineLimitComposer(
                            key: ValueKey(
                              _desktopEditingTarget?.packageName ?? '__new__',
                            ),
                            existing: _desktopEditingTarget,
                            availableApps: installedApps
                                .where(
                                  (a) => !effectiveLimits.any(
                                    (l) => l.packageName == a.packageName,
                                  ),
                                )
                                .toList(growable: false),
                            onClearSelection: () =>
                                setState(() => _desktopEditingTarget = null),
                            onSubmit: (result, isEdit) async {
                              final notifier = ref.read(
                                limitsActionsProvider.notifier,
                              );
                              if (isEdit) {
                                await notifier.updateLimit(result);
                              } else {
                                await notifier.addLimit(result);
                              }
                              if (mounted) {
                                setState(() => _desktopEditingTarget = null);
                              }
                            },
                          ),
                          const SizedBox(height: 18),
                          DesktopPanel(
                            title: 'Midnight Raise-Tomorrow Guard',
                            subtitle: 'Anti-impulse enforcement policy',
                            icon: Icons.lock_clock_outlined,
                            accentColor: palette.streakAccent,
                            child: Text(
                              '• Tightening a daily cap takes effect immediately across synced devices.\n'
                              '• Raising or deleting an existing cap schedules a pending change for 00:00 local midnight so impulses cannot bypass an active block today.',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.55,
                                color: scheme.onSurfaceVariant,
                              ),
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

  Widget _buildDesktopRuleRow({
    required BuildContext context,
    required AppLimit limit,
    required String title,
    required AsyncValue<void> actionsState,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isSelected = _desktopEditingTarget?.packageName == limit.packageName;
    final isPendingRemove = limit.pendingRemove == true;
    final hasPendingRaise = limit.pendingMinutes != null;

    String statusLabel = 'Enforced Now';
    Color statusColor = palette.storageAccent;
    if (isPendingRemove) {
      statusLabel = 'Removes Tomorrow';
      statusColor = scheme.error;
    } else if (hasPendingRaise) {
      statusLabel =
          '→ ${formatHoursMinutes(limit.pendingMinutes!)} Tomorrow';
      statusColor = palette.streakAccent;
    }

    return DesktopInteractiveRow(
      isSelected: isSelected,
      onTap: () => setState(() => _desktopEditingTarget = limit),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  limit.packageName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${formatHoursMinutes(limit.limitMinutes)} / day',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Align(
              alignment: Alignment.centerLeft,
              child: StatusPill(
                label: statusLabel,
                color: statusColor,
                compact: true,
              ),
            ),
          ),
          SizedBox(
            width: 104,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Edit limit',
                  iconSize: 18,
                  onPressed: () =>
                      setState(() => _desktopEditingTarget = limit),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Delete limit',
                  iconSize: 18,
                  onPressed: actionsState.isLoading
                      ? null
                      : () => ref
                            .read(limitsActionsProvider.notifier)
                            .deleteLimit(limit.packageName),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _friendlyDesktopPackageLabel(String pkg) {
    const known = <String, String>{
      'com.instagram.android': 'Instagram',
      'com.google.android.youtube': 'YouTube',
      'com.zhiliaoapp.musically': 'TikTok',
      'com.reddit.frontpage': 'Reddit',
      'com.twitter.android': 'X (Twitter)',
    };
    return known[pkg] ?? pkg;
  }

  TextStyle _colStyle(ColorScheme scheme) => TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.9,
    color: scheme.onSurfaceVariant,
  );
}

// ---------------------------------------------------------------------------
// DESKTOP PERSISTENT INLINE COMPOSER
// ---------------------------------------------------------------------------

class _DesktopInlineLimitComposer extends StatefulWidget {
  const _DesktopInlineLimitComposer({
    super.key,
    required this.existing,
    required this.availableApps,
    required this.onClearSelection,
    required this.onSubmit,
  });

  final AppLimit? existing;
  final List<InstalledApp> availableApps;
  final VoidCallback onClearSelection;
  final Future<void> Function(AppLimit limit, bool isEdit) onSubmit;

  @override
  State<_DesktopInlineLimitComposer> createState() =>
      _DesktopInlineLimitComposerState();
}

class _DesktopInlineLimitComposerState
    extends State<_DesktopInlineLimitComposer> {
  static const List<(String, String)> _desktopQuickPackages = <(String, String)>[
    ('Instagram', 'com.instagram.android'),
    ('YouTube', 'com.google.android.youtube'),
    ('TikTok', 'com.zhiliaoapp.musically'),
    ('Reddit', 'com.reddit.frontpage'),
    ('X', 'com.twitter.android'),
  ];

  late final TextEditingController _packageController;
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;
  String? _errorText;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final total = existing?.limitMinutes ?? 60;
    final h = total ~/ 60;
    final m = total % 60;

    _packageController = TextEditingController(
      text:
          existing?.packageName ??
          (widget.availableApps.isNotEmpty
              ? widget.availableApps.first.packageName
              : ''),
    );
    _hoursController = TextEditingController(text: h > 0 ? '$h' : '');
    _minutesController = TextEditingController(text: m > 0 ? '$m' : '');
  }

  @override
  void dispose() {
    _packageController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  void _applyPreset(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    setState(() {
      _hoursController.text = h > 0 ? '$h' : '';
      _minutesController.text = m > 0 ? '$m' : '';
      _errorText = null;
    });
  }

  Future<void> _submit() async {
    final pkg = _isEditing
        ? widget.existing!.packageName
        : _packageController.text.trim();
    if (pkg.isEmpty) {
      setState(() => _errorText = 'Select or enter an Android package ID.');
      return;
    }

    final rawH = _hoursController.text.trim();
    final rawM = _minutesController.text.trim();
    final h = rawH.isEmpty ? 0 : int.tryParse(rawH);
    final m = rawM.isEmpty ? 0 : int.tryParse(rawM);

    if (h == null || m == null || h < 0 || m < 0) {
      setState(() => _errorText = 'Enter valid hours and minutes.');
      return;
    }

    final total = h * 60 + m;
    if (total <= 0 || total > 24 * 60) {
      setState(
        () => _errorText = 'Set a daily limit between 1 minute and 24 hours.',
      );
      return;
    }

    final model = _isEditing
        ? widget.existing!.copyWith(limitMinutes: total, focusOnly: false)
        : AppLimit(packageName: pkg, limitMinutes: total, focusOnly: false);

    setState(() => _errorText = null);
    await widget.onSubmit(model, _isEditing);
  }

  @override
  Widget build(BuildContext context) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return DesktopPanel(
      title: _isEditing ? 'Edit Selected Rule' : 'Rule Composer',
      subtitle: _isEditing
          ? widget.existing!.packageName
          : 'Syncs to Supabase & Android enforcement service',
      icon: _isEditing ? Icons.edit_note_rounded : Icons.add_moderator_outlined,
      accentColor: palette.focusAccent,
      trailing: _isEditing
          ? TextButton(
              onPressed: widget.onClearSelection,
              child: const Text('New instead'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_isEditing) ...[
            TextField(
              controller: _packageController,
              decoration: const InputDecoration(
                labelText: 'Android package identifier',
                helperText: 'Quick-pick a common package below or type custom',
                hintText: 'e.g. com.instagram.android',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (label, pkg) in _desktopQuickPackages)
                  ActionChip(
                    label: Text(label),
                    onPressed: () => setState(() {
                      _packageController.text = pkg;
                      _errorText = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _hoursController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Hours',
                    helperText: '0 – 24',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _minutesController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Minutes',
                    helperText: '0 – 59',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ActionChip(
                label: const Text('15m'),
                onPressed: () => _applyPreset(15),
              ),
              ActionChip(
                label: const Text('30m'),
                onPressed: () => _applyPreset(30),
              ),
              ActionChip(
                label: const Text('1h'),
                onPressed: () => _applyPreset(60),
              ),
              ActionChip(
                label: const Text('2h'),
                onPressed: () => _applyPreset(120),
              ),
              ActionChip(
                label: const Text('4h'),
                onPressed: () => _applyPreset(240),
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: TextStyle(
                color: scheme.error,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _submit,
            icon: Icon(
              _isEditing ? Icons.check_rounded : Icons.add_rounded,
              size: 18,
            ),
            label: Text(_isEditing ? 'Update Quota Rule' : 'Save Quota Rule'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// MOBILE MODAL EDITOR DIALOG
// ---------------------------------------------------------------------------

class _LimitEditorDialog extends StatefulWidget {
  const _LimitEditorDialog({
    required this.existing,
    required this.availableApps,
  });

  final AppLimit? existing;
  final List<InstalledApp> availableApps;

  @override
  State<_LimitEditorDialog> createState() => _LimitEditorDialogState();
}

class _LimitEditorDialogState extends State<_LimitEditorDialog> {
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;
  late final TextEditingController _packageController;
  String? _selectedPackage;
  String? _errorText;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final totalMinutes = existing?.limitMinutes ?? 0;
    final initHours = totalMinutes ~/ 60;
    final initMins = totalMinutes % 60;

    _hoursController = TextEditingController(
      text: initHours > 0 ? '$initHours' : '',
    );
    _minutesController = TextEditingController(
      text: initMins > 0 ? '$initMins' : '',
    );
    _packageController = TextEditingController(
      text: existing?.packageName ?? '',
    );
    _selectedPackage =
        existing?.packageName ??
        (widget.availableApps.isNotEmpty
            ? widget.availableApps.first.packageName
            : null);
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _packageController.dispose();
    super.dispose();
  }

  void _applyPresetMinutes(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    setState(() {
      _hoursController.text = h > 0 ? '$h' : '';
      _minutesController.text = m > 0 ? '$m' : '';
      _errorText = null;
    });
  }

  void _save() {
    final pkg = _isEditing
        ? widget.existing!.packageName
        : (widget.availableApps.isNotEmpty
              ? (_selectedPackage ?? '')
              : _packageController.text.trim());

    if (pkg.isEmpty) {
      setState(() => _errorText = 'Choose or enter an app package name.');
      return;
    }

    final rawHours = _hoursController.text.trim();
    final rawMinutes = _minutesController.text.trim();
    final hours = rawHours.isEmpty ? 0 : int.tryParse(rawHours);
    final mins = rawMinutes.isEmpty ? 0 : int.tryParse(rawMinutes);

    if (hours == null || mins == null || hours < 0 || mins < 0) {
      setState(() => _errorText = 'Enter valid hours and minutes.');
      return;
    }

    final totalMinutes = (hours * 60) + mins;
    if (totalMinutes <= 0 || totalMinutes > 24 * 60) {
      setState(
        () => _errorText = 'Set a daily limit between 1 minute and 24 hours.',
      );
      return;
    }

    final updated = widget.existing != null
        ? widget.existing!.copyWith(
            limitMinutes: totalMinutes,
            focusOnly: false,
          )
        : AppLimit(
            packageName: pkg,
            limitMinutes: totalMinutes,
            focusOnly: false,
          );

    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit daily limit' : 'Add daily limit'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isEditing)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.apps_rounded),
                  title: Text(widget.existing!.packageName),
                )
              else if (widget.availableApps.isNotEmpty) ...[
                const Text(
                  'Select app',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: ListView.builder(
                    itemCount: widget.availableApps.length,
                    itemBuilder: (context, index) {
                      final app = widget.availableApps[index];
                      final isSelected = app.packageName == _selectedPackage;
                      return ListTile(
                        dense: true,
                        selected: isSelected,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        title: Text(app.name),
                        subtitle: Text(app.packageName),
                        trailing: isSelected ? const Icon(Icons.check) : null,
                        onTap: () {
                          setState(() {
                            _selectedPackage = app.packageName;
                            _errorText = null;
                          });
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
                TextField(
                  controller: _packageController,
                  decoration: const InputDecoration(
                    labelText: 'App package name',
                    helperText: 'Android application package ID',
                    hintText: 'e.g. com.instagram.android',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const Text(
                'Daily usage limit',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('limit_hours_field'),
                      controller: _hoursController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Hours',
                        hintText: 'e.g. 4',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('limit_minutes_field'),
                      controller: _minutesController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Minutes',
                        hintText: 'e.g. 30',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: const Text('30m'),
                    onPressed: () => _applyPresetMinutes(30),
                  ),
                  ActionChip(
                    label: const Text('1h'),
                    onPressed: () => _applyPresetMinutes(60),
                  ),
                  ActionChip(
                    label: const Text('2h'),
                    onPressed: () => _applyPresetMinutes(120),
                  ),
                  ActionChip(
                    label: const Text('4h'),
                    onPressed: () => _applyPresetMinutes(240),
                  ),
                ],
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
