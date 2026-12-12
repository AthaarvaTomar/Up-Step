import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/focus_session.dart';
import '../../ui/adaptive/layout_breakpoints.dart';
import '../../ui/desktop/desktop_components.dart';
import '../../ui/mobile/mobile_components.dart';
import '../../ui/motion/app_motion.dart';
import '../../ui/theme/app_theme.dart';
import 'pomodoro_providers.dart';
import 'pomodoro_schedule.dart';

enum _ClockSetupStep { focus, breakTime }

/// Standalone Focus / Pomodoro timer screen with separate Mobile vs Desktop UX:
/// - **Mobile (`< 840px`):** Two-step animated radial dial (`1. Focus` -> `2. Break`)
///   optimized for vertical one-handed thumb operation.
/// - **Desktop (`>= 840px`):** Split-pane Chronometer Studio with a live radial
///   stage on the left and a simultaneous dual-slider parameter deck + live
///   window schedule timeline on the right.
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  final _subjectController = TextEditingController(text: 'Study');
  int _focusMinutes = 25;
  int _breakMinutes = 5;
  int _cycles = 4;
  bool _skipBreak = false;
  _ClockSetupStep _setupStep = _ClockSetupStep.focus;

  @override
  void dispose() {
    _subjectController.dispose();
    super.dispose();
  }

  String _formatRemaining(int remainingMs) {
    final totalSeconds = (remainingMs / 1000).ceil().clamp(0, 360000);
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _phaseLabel(PomodoroPhaseType phase) {
    switch (phase) {
      case PomodoroPhaseType.focus:
        return 'Focus Session';
      case PomodoroPhaseType.shortBreak:
        return 'Short Break';
      case PomodoroPhaseType.longBreak:
        return 'Long Break';
    }
  }

  PomodoroSchedule _buildPreviewSchedule() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return PomodoroSchedule.build(
      sessionId: 'preview',
      subject: _subjectController.text.trim().isEmpty
          ? 'Study'
          : _subjectController.text.trim(),
      focusMin: _focusMinutes,
      breakMin: _skipBreak ? 0 : _breakMinutes,
      cycles: _skipBreak ? 1 : _cycles,
      skipBreak: _skipBreak,
      startedAtMs: nowMs,
    );
  }

  void _startPomodoro() {
    ref.read(pomodoroProvider.notifier).startSession(
      subject: _subjectController.text,
      focusMin: _focusMinutes,
      breakMin: _skipBreak ? 0 : _breakMinutes,
      cycles: _skipBreak ? 1 : _cycles,
      skipBreak: _skipBreak,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pomodoro = ref.watch(pomodoroProvider);

    return PlatformAdaptiveBuilder(
      mobileBuilder: (_) => _buildMobileScaffold(context, pomodoro),
      desktopBuilder: (_) => _buildDesktopStudio(context, pomodoro),
    );
  }

  // -------------------------------------------------------------------------
  // MOBILE TOUCH EXPERIENCE (< 840px)
  // -------------------------------------------------------------------------

  Widget _buildMobileScaffold(BuildContext context, PomodoroState pomodoro) {
    final schedule = pomodoro.activeSchedule;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus Timer'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/clock'),
            icon: const Icon(Icons.flip_camera_android_outlined, size: 18),
            label: const Text('Flip Clock'),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        child: schedule == null
            ? _buildMobileSetupBody(context, pomodoro.lastFinishedSession)
            : _buildMobileActiveBody(context, pomodoro, schedule),
      ),
    );
  }

  Widget _buildMobileSetupBody(
    BuildContext context,
    FocusSession? lastFinished,
  ) {
    final palette = FocusMemePalette.of(context);
    final focusAccent = palette.focusAccent;
    final breakAccent = palette.breakAccent;
    final isBreakStep = !_skipBreak && _setupStep == _ClockSetupStep.breakTime;
    final activeColor = isBreakStep ? breakAccent : focusAccent;
    final displayedMinutes = isBreakStep ? _breakMinutes : _focusMinutes;
    final maxScale = isBreakStep ? 60.0 : 120.0;
    final presets = isBreakStep
        ? const <int>[5, 10, 15, 20, 30]
        : const <int>[15, 25, 45, 60, 90];

    return ListView(
      key: const ValueKey('mobile_focus_setup'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        if (lastFinished != null) ...[
          MobileTouchCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  lastFinished.status == FocusSessionStatus.completed
                      ? Icons.check_circle_rounded
                      : Icons.cancel_outlined,
                  color: lastFinished.status == FocusSessionStatus.completed
                      ? breakAccent
                      : Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${lastFinished.subject} (${lastFinished.status.name}) • '
                    '${lastFinished.focusMinutesDone} focus min logged',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        // 2-Step Focus vs Break pill switcher
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: focusAccent,
                  backgroundColor: !isBreakStep
                      ? focusAccent.withValues(alpha: 0.14)
                      : null,
                  side: BorderSide(
                    color: focusAccent,
                    width: !isBreakStep ? 2 : 1,
                  ),
                ),
                onPressed: () =>
                    setState(() => _setupStep = _ClockSetupStep.focus),
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: Text('1. Focus (${_focusMinutes}m)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _skipBreak ? Colors.grey : breakAccent,
                  backgroundColor: isBreakStep
                      ? breakAccent.withValues(alpha: 0.14)
                      : null,
                  side: BorderSide(
                    color: _skipBreak ? Colors.grey : breakAccent,
                    width: isBreakStep ? 2 : 1,
                  ),
                ),
                onPressed: _skipBreak
                    ? null
                    : () => setState(
                        () => _setupStep = _ClockSetupStep.breakTime,
                      ),
                icon: const Icon(Icons.coffee_outlined, size: 18),
                label: Text(
                  _skipBreak
                      ? '2. Break (Skipped)'
                      : '2. Break (${_breakMinutes}m)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Custom Animated Radial Dial
        Center(
          child: AnimatedRadialGauge(
            size: 216,
            strokeWidth: 9,
            progress: (displayedMinutes / maxScale).clamp(0.05, 1.0),
            accentColor: activeColor,
            semanticLabel: isBreakStep
                ? 'Break duration dial'
                : 'Focus duration dial',
            semanticValue: '$displayedMinutes minutes',
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isBreakStep ? Icons.coffee_outlined : Icons.timer_outlined,
                  color: activeColor,
                  size: 26,
                ),
                const SizedBox(height: 4),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    isBreakStep ? 'BREAK CLOCK' : 'FOCUS CLOCK',
                    key: ValueKey(isBreakStep),
                    style: TextStyle(
                      color: activeColor,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${displayedMinutes.toString().padLeft(2, '0')}:00',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: activeColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  isBreakStep
                      ? 'How long for your break?'
                      : 'How long before a break?',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: 'Decrease by 5 minutes',
              onPressed: () {
                setState(() {
                  if (isBreakStep) {
                    _breakMinutes = (_breakMinutes - 5).clamp(1, 60);
                  } else {
                    _focusMinutes = (_focusMinutes - 5).clamp(5, 180);
                  }
                });
              },
              icon: const Text('-5'),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Decrease by 1 minute',
              onPressed: () {
                setState(() {
                  if (isBreakStep) {
                    _breakMinutes = (_breakMinutes - 1).clamp(1, 60);
                  } else {
                    _focusMinutes = (_focusMinutes - 1).clamp(1, 180);
                  }
                });
              },
              icon: const Icon(Icons.remove),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Increase by 1 minute',
              onPressed: () {
                setState(() {
                  if (isBreakStep) {
                    _breakMinutes = (_breakMinutes + 1).clamp(1, 60);
                  } else {
                    _focusMinutes = (_focusMinutes + 1).clamp(1, 180);
                  }
                });
              },
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Increase by 5 minutes',
              onPressed: () {
                setState(() {
                  if (isBreakStep) {
                    _breakMinutes = (_breakMinutes + 5).clamp(1, 60);
                  } else {
                    _focusMinutes = (_focusMinutes + 5).clamp(5, 180);
                  }
                });
              },
              icon: const Text('+5'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final preset in presets)
              ChoiceChip(
                label: Text('${preset}m'),
                selected: displayedMinutes == preset,
                selectedColor: activeColor.withValues(alpha: 0.22),
                onSelected: (_) {
                  setState(() {
                    if (isBreakStep) {
                      _breakMinutes = preset;
                    } else {
                      _focusMinutes = preset;
                    }
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Skip break completely'),
          subtitle: const Text('Run focus session without a break timer'),
          value: _skipBreak,
          onChanged: (value) {
            setState(() {
              _skipBreak = value ?? false;
              if (_skipBreak) {
                _setupStep = _ClockSetupStep.focus;
              }
            });
          },
        ),
        if (!_skipBreak) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Pomodoro cycles'),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1')),
                  ButtonSegment(value: 2, label: Text('2')),
                  ButtonSegment(value: 4, label: Text('4')),
                ],
                selected: {_cycles},
                onSelectionChanged: (selection) {
                  setState(() => _cycles = selection.first);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _subjectController,
          decoration: const InputDecoration(
            labelText: 'Session label / subject',
            helperText: 'Grouped in your daily focus breakdown',
          ),
        ),
        const SizedBox(height: 14),
        if (!_skipBreak && !isBreakStep) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: breakAccent,
              side: BorderSide(color: breakAccent),
            ),
            onPressed: () =>
                setState(() => _setupStep = _ClockSetupStep.breakTime),
            icon: const Icon(Icons.coffee_outlined),
            label: const Text('Next: Set Break Time'),
          ),
          const SizedBox(height: 8),
        ],
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: activeColor),
          onPressed: _startPomodoro,
          child: const Text('Start'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => context.push('/clock'),
          icon: const Icon(Icons.nightlight_round),
          label: const Text('Full-Screen Flip Clock'),
        ),
      ],
    );
  }

  Widget _buildMobileActiveBody(
    BuildContext context,
    PomodoroState pomodoro,
    PomodoroSchedule schedule,
  ) {
    final palette = FocusMemePalette.of(context);
    final nowMs =
        ref.watch(pomodoroNowProvider).value ??
        DateTime.now().millisecondsSinceEpoch;

    if (schedule.isCompleted(nowMs)) {
      Future.microtask(
        () => ref
            .read(pomodoroProvider.notifier)
            .completeIfFinished(nowMsOverride: nowMs),
      );
    }

    final current = schedule.currentWindow(nowMs) ?? schedule.windows.last;
    final isBreak = current.phase != PomodoroPhaseType.focus;
    final phaseColor = isBreak ? palette.breakAccent : palette.focusAccent;
    final remainingMs = (current.endMs - nowMs).clamp(0, current.durationMs);
    final progress = current.durationMs == 0
        ? 1.0
        : ((nowMs - current.startMs) / current.durationMs).clamp(0.0, 1.0);
    final waitSeconds = pomodoro.remainingQuitWaitSeconds(nowMs);
    final canConfirm = pomodoro.canConfirmQuit(nowMs);

    return ListView(
      key: const ValueKey('mobile_focus_active'),
      padding: const EdgeInsets.all(16),
      children: [
        MobileTouchCard(
          accentBorderColor: phaseColor.withValues(alpha: 0.45),
          backgroundColor: phaseColor.withValues(alpha: 0.08),
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              StatusPill(
                label: _phaseLabel(current.phase).toUpperCase(),
                icon: isBreak ? Icons.coffee_outlined : Icons.bolt_rounded,
                color: phaseColor,
              ),
              const SizedBox(height: 8),
              Text(
                schedule.cycles > 1
                    ? '${schedule.subject} • Cycle ${current.cycleIndex} of ${schedule.cycles}'
                    : schedule.subject,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 18),
              AnimatedRadialGauge(
                size: 204,
                strokeWidth: 9,
                progress: 1.0 - progress,
                accentColor: phaseColor,
                semanticLabel: 'Active session countdown',
                semanticValue: _formatRemaining(remainingMs),
                center: Text(
                  _formatRemaining(remainingMs),
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: phaseColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              LinearProgressIndicator(
                value: progress,
                color: phaseColor,
                backgroundColor: phaseColor.withValues(alpha: 0.16),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => context.push('/clock'),
          icon: const Icon(Icons.nightlight_round),
          label: const Text('Full-Screen Flip Clock'),
        ),
        const SizedBox(height: 8),
        if (pomodoro.quitRequestedAtMs == null)
          OutlinedButton(
            onPressed: () => ref.read(pomodoroProvider.notifier).requestQuit(),
            child: const Text('Quit'),
          )
        else ...[
          FilledButton(
            onPressed: canConfirm && !pomodoro.isSaving
                ? () => ref.read(pomodoroProvider.notifier).confirmQuit()
                : null,
            child: Text(
              canConfirm ? 'Confirm Quit' : 'Wait ${waitSeconds}s to quit',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => ref.read(pomodoroProvider.notifier).cancelQuit(),
            child: const Text('Keep Going'),
          ),
        ],
      ],
    );
  }

  // -------------------------------------------------------------------------
  // DESKTOP CHRONOMETER STUDIO (>= 840px)
  // -------------------------------------------------------------------------

  Widget _buildDesktopStudio(BuildContext context, PomodoroState pomodoro) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final activeSchedule = pomodoro.activeSchedule;
    final previewSchedule = activeSchedule ?? _buildPreviewSchedule();
    final nowMs =
        ref.watch(pomodoroNowProvider).value ??
        DateTime.now().millisecondsSinceEpoch;

    if (activeSchedule != null && activeSchedule.isCompleted(nowMs)) {
      Future.microtask(
        () => ref
            .read(pomodoroProvider.notifier)
            .completeIfFinished(nowMsOverride: nowMs),
      );
    }

    final isRunning =
        activeSchedule != null && !activeSchedule.isCompleted(nowMs);
    final activeWindow = isRunning
        ? (activeSchedule.currentWindow(nowMs) ?? activeSchedule.windows.last)
        : null;
    final isBreak =
        activeWindow != null && activeWindow.phase != PomodoroPhaseType.focus;
    final stageAccent = isBreak ? palette.breakAccent : palette.focusAccent;
    final finishEta = DateFormat.jm().format(
      DateTime.fromMillisecondsSinceEpoch(previewSchedule.endAtMs),
    );

    return Scaffold(
      backgroundColor: palette.desktopCanvas,
      body: Column(
        children: [
          DesktopWorkspaceHeader(
            eyebrow: 'Pomodoro Chronometer',
            title: 'Focus Studio',
            subtitle:
                'Configure multi-cycle focus & recovery windows side-by-side or switch to the OLED desk clock.',
            badges: [
              StatusPill(
                label: isRunning
                    ? '${_phaseLabel(activeWindow!.phase)} Live'
                    : '${previewSchedule.totalFocusMinutes}m Total Focus',
                icon: isRunning ? Icons.timelapse_rounded : Icons.bolt_rounded,
                color: stageAccent,
                compact: true,
              ),
              StatusPill(
                label: 'ETA $finishEta',
                icon: Icons.schedule_rounded,
                color: scheme.secondary,
                compact: true,
              ),
            ],
            actions: [
              OutlinedButton.icon(
                onPressed: () => context.push('/clock'),
                icon: const Icon(Icons.nightlight_round, size: 17),
                label: const Text('Full-Screen Flip Clock'),
              ),
              if (!isRunning)
                FilledButton.icon(
                  onPressed: _startPomodoro,
                  style: FilledButton.styleFrom(backgroundColor: stageAccent),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Start Session'),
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
                    // LEFT STAGE: Precision Radial Chronometer Canvas
                    Expanded(
                      flex: 6,
                      child: _buildDesktopChronometerStage(
                        context: context,
                        pomodoro: pomodoro,
                        activeSchedule: activeSchedule,
                        activeWindow: activeWindow,
                        isRunning: isRunning,
                        nowMs: nowMs,
                        stageAccent: stageAccent,
                      ),
                    ),
                    const SizedBox(width: 22),
                    // RIGHT DECK: Simultaneous Dual-Parameter Inspector & Timeline
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          if (!isRunning)
                            _buildDesktopParameterDeck(context, palette)
                          else
                            _buildDesktopActiveSummaryPanel(
                              context,
                              activeSchedule,
                              activeWindow!,
                              stageAccent,
                            ),
                          const SizedBox(height: 20),
                          _buildDesktopTimelinePanel(
                            context: context,
                            schedule: previewSchedule,
                            isRunning: isRunning,
                            nowMs: nowMs,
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

  Widget _buildDesktopChronometerStage({
    required BuildContext context,
    required PomodoroState pomodoro,
    required PomodoroSchedule? activeSchedule,
    required PomodoroWindow? activeWindow,
    required bool isRunning,
    required int nowMs,
    required Color stageAccent,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final lastFinished = pomodoro.lastFinishedSession;

    final remainingMs = isRunning
        ? (activeWindow!.endMs - nowMs).clamp(0, activeWindow.durationMs)
        : _focusMinutes * 60000;
    final progress = isRunning
        ? (activeWindow!.durationMs == 0
              ? 1.0
              : ((nowMs - activeWindow.startMs) / activeWindow.durationMs)
                    .clamp(0.0, 1.0))
        : (_focusMinutes / 120.0).clamp(0.08, 1.0);

    final waitSeconds = pomodoro.remainingQuitWaitSeconds(nowMs);
    final canConfirm = pomodoro.canConfirmQuit(nowMs);

    return DesktopPanel(
      title: isRunning ? 'Live Chronometer' : 'Studio Dial Preview',
      subtitle: isRunning
          ? '${activeSchedule!.subject} • Cycle ${activeWindow!.cycleIndex} of ${activeSchedule.cycles}'
          : 'Derived from absolute timestamps so sessions survive restarts',
      icon: Icons.av_timer_rounded,
      accentColor: stageAccent,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
      child: Column(
        children: [
          if (lastFinished != null && !isRunning) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: palette.storageAccent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: palette.storageAccent.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    lastFinished.status == FocusSessionStatus.completed
                        ? Icons.verified_rounded
                        : Icons.info_outline_rounded,
                    size: 18,
                    color: lastFinished.status == FocusSessionStatus.completed
                        ? palette.storageAccent
                        : scheme.error,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Last session: ${lastFinished.subject} (${lastFinished.status.name}) • '
                      '${lastFinished.focusMinutesDone}m logged',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          AnimatedRadialGauge(
            size: 286,
            strokeWidth: 11,
            tickCount: 60,
            progress: isRunning ? (1.0 - progress) : progress,
            accentColor: stageAccent,
            semanticLabel: 'Focus Studio Chronometer',
            semanticValue: isRunning
                ? _formatRemaining(remainingMs)
                : '$_focusMinutes minutes',
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusPill(
                  label: isRunning
                      ? _phaseLabel(activeWindow!.phase).toUpperCase()
                      : 'FOCUS CLOCK',
                  color: stageAccent,
                  compact: true,
                ),
                const SizedBox(height: 12),
                Text(
                  isRunning
                      ? _formatRemaining(remainingMs)
                      : '${_focusMinutes.toString().padLeft(2, '0')}:00',
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    color: stageAccent,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isRunning
                      ? activeSchedule!.subject
                      : (_skipBreak
                            ? 'Uninterrupted single block'
                            : '$_cycles cycles • ${_breakMinutes}m breaks'),
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          if (isRunning) ...[
            LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: stageAccent,
              backgroundColor: stageAccent.withValues(alpha: 0.14),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (pomodoro.quitRequestedAtMs == null)
                  OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(pomodoroProvider.notifier).requestQuit(),
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: const Text('Quit Session (10s friction)'),
                  )
                else ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                    ),
                    onPressed: canConfirm && !pomodoro.isSaving
                        ? () =>
                              ref.read(pomodoroProvider.notifier).confirmQuit()
                        : null,
                    icon: const Icon(Icons.warning_amber_rounded, size: 18),
                    label: Text(
                      canConfirm
                          ? 'Confirm Quit'
                          : 'Wait ${waitSeconds}s to quit',
                    ),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () =>
                        ref.read(pomodoroProvider.notifier).cancelQuit(),
                    child: const Text('Keep Going'),
                  ),
                ],
              ],
            ),
          ] else
            SizedBox(
              width: 260,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: stageAccent,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: _startPomodoro,
                icon: const Icon(Icons.bolt_rounded),
                label: const Text('Start'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDesktopParameterDeck(
    BuildContext context,
    FocusMemePalette palette,
  ) {
    final scheme = Theme.of(context).colorScheme;

    return DesktopPanel(
      title: 'Session Parameters',
      subtitle: 'Simultaneous focus, recovery, and cycle controls',
      icon: Icons.tune_rounded,
      accentColor: palette.focusAccent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _subjectController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Session label / subject',
              helperText: 'Logged to your daily subject breakdown & Supabase',
              prefixIcon: Icon(Icons.bookmark_border_rounded, size: 19),
            ),
          ),
          const SizedBox(height: 18),
          // Simultaneous Focus Slider + Quick Presets
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 16,
                    color: palette.focusAccent,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Focus Window',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ),
              StatusPill(
                label: '$_focusMinutes min',
                color: palette.focusAccent,
                compact: true,
              ),
            ],
          ),
          Slider(
            value: _focusMinutes.clamp(5, 120).toDouble(),
            min: 5,
            max: 120,
            divisions: 23,
            activeColor: palette.focusAccent,
            label: '${_focusMinutes}m',
            onChanged: (v) => setState(() => _focusMinutes = v.round()),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in const <int>[15, 25, 45, 60, 90])
                ChoiceChip(
                  label: Text('${preset}m'),
                  selected: _focusMinutes == preset,
                  selectedColor: palette.focusAccent.withValues(alpha: 0.2),
                  onSelected: (_) => setState(() => _focusMinutes = preset),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(color: palette.panelBorder),
          const SizedBox(height: 14),
          // Simultaneous Break Slider + Skip Toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.coffee_outlined,
                    size: 16,
                    color: _skipBreak
                        ? scheme.onSurfaceVariant
                        : palette.breakAccent,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Recovery Break',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Skip break',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Switch(
                    value: _skipBreak,
                    onChanged: (val) => setState(() => _skipBreak = val),
                  ),
                ],
              ),
            ],
          ),
          if (!_skipBreak) ...[
            Slider(
              value: _breakMinutes.clamp(1, 45).toDouble(),
              min: 1,
              max: 45,
              divisions: 44,
              activeColor: palette.breakAccent,
              label: '${_breakMinutes}m',
              onChanged: (v) => setState(() => _breakMinutes = v.round()),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in const <int>[5, 10, 15, 20, 30])
                  ChoiceChip(
                    label: Text('${preset}m'),
                    selected: _breakMinutes == preset,
                    selectedColor: palette.breakAccent.withValues(alpha: 0.2),
                    onSelected: (_) => setState(() => _breakMinutes = preset),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Pomodoro cycles',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1')),
                    ButtonSegment(value: 2, label: Text('2')),
                    ButtonSegment(value: 4, label: Text('4')),
                  ],
                  selected: {_cycles},
                  onSelectionChanged: (s) => setState(() => _cycles = s.first),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopActiveSummaryPanel(
    BuildContext context,
    PomodoroSchedule schedule,
    PomodoroWindow currentWindow,
    Color accent,
  ) {
    return DesktopPanel(
      title: 'Active Session Telemetry',
      subtitle: 'Strict schedule locked until completion or 10s quit',
      icon: Icons.lock_clock_outlined,
      accentColor: accent,
      child: Row(
        children: [
          Expanded(
            child: _DesktopInlineMetric(
              label: 'Subject',
              value: schedule.subject,
            ),
          ),
          Expanded(
            child: _DesktopInlineMetric(
              label: 'Cycle',
              value: '${currentWindow.cycleIndex} / ${schedule.cycles}',
            ),
          ),
          Expanded(
            child: _DesktopInlineMetric(
              label: 'Total Focus',
              value: '${schedule.totalFocusMinutes}m',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopTimelinePanel({
    required BuildContext context,
    required PomodoroSchedule schedule,
    required bool isRunning,
    required int nowMs,
  }) {
    final palette = FocusMemePalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final fmt = DateFormat.jm();

    return DesktopPanel(
      title: isRunning ? 'Live Window Progression' : 'Planned Window Schedule',
      subtitle: '${schedule.windows.length} sequential intervals',
      icon: Icons.view_timeline_outlined,
      accentColor: palette.breakAccent,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < schedule.windows.length; i++)
            Builder(
              builder: (context) {
                final w = schedule.windows[i];
                final isFocus = w.phase == PomodoroPhaseType.focus;
                final wColor = isFocus
                    ? palette.focusAccent
                    : palette.breakAccent;
                final isCurrent = isRunning && w.contains(nowMs);
                final isDone = isRunning && nowMs >= w.endMs;
                final startStr = fmt.format(
                  DateTime.fromMillisecondsSinceEpoch(w.startMs),
                );
                final endStr = fmt.format(
                  DateTime.fromMillisecondsSinceEpoch(w.endMs),
                );

                return DesktopInteractiveRow(
                  isSelected: isCurrent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isDone
                            ? Icons.check_circle_rounded
                            : (isFocus
                                  ? Icons.bolt_rounded
                                  : Icons.coffee_outlined),
                        size: 16,
                        color: isDone ? palette.storageAccent : wColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${_phaseLabel(w.phase)} #${w.cycleIndex}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isCurrent
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '$startStr – $endStr',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 10),
                      StatusPill(
                        label: '${(w.durationMs / 60000).round()}m',
                        color: wColor,
                        compact: true,
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _DesktopInlineMetric extends StatelessWidget {
  const _DesktopInlineMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
