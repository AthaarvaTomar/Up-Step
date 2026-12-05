import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_screen.dart';
import '../../data/app_limit.dart';
import '../../native/installed_app.dart';
import 'limits_providers.dart';
import 'limits_stream_provider.dart';

/// Screen for viewing, adding, editing, and deleting per-app daily usage limits.
class LimitsScreen extends ConsumerWidget {
  const LimitsScreen({super.key});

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

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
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
  Widget build(BuildContext context, WidgetRef ref) {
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
                ? const Center(
                    child: Text('No app limits yet. Tap + to add one.'),
                  )
                : Builder(
                    builder: (context) {
                      final existingPackages = effectiveLimits
                          .map((l) => l.packageName)
                          .toSet();
                      return ListView.builder(
                        itemCount: effectiveLimits.length,
                        itemBuilder: (context, index) {
                          final limit = effectiveLimits[index];
                          final title =
                              appNames[limit.packageName] ?? limit.packageName;

                          return ListTile(
                            title: Text(title),
                            subtitle: Text(_formatSubtitle(limit)),
                            isThreeLine: true,
                            onTap: actionsState.isLoading
                                ? null
                                : () => _openEditor(
                                    context,
                                    ref,
                                    existing: limit,
                                    installedApps: installedApps,
                                    existingPackages: existingPackages,
                                  ),
                            trailing: IconButton(
                              tooltip: 'Delete limit',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: actionsState.isLoading
                                  ? null
                                  : () => ref
                                        .read(limitsActionsProvider.notifier)
                                        .deleteLimit(limit.packageName),
                            ),
                          );
                        },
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
            : () {
                final existingPackages = effectiveLimits
                    .map((l) => l.packageName)
                    .toSet();
                _openEditor(
                  context,
                  ref,
                  installedApps: installedApps,
                  existingPackages: existingPackages,
                );
              },
        child: const Icon(Icons.add),
      ),
    );
  }
}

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
                  title: Text(widget.existing!.packageName),
                )
              else if (widget.availableApps.isNotEmpty) ...[
                const Text('Select app'),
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
                    hintText: 'e.g. com.instagram.android',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const Text('Daily usage limit'),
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
                        border: OutlineInputBorder(),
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
                        border: OutlineInputBorder(),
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
