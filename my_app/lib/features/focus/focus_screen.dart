import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/focus_session.dart';
import 'pomodoro_providers.dart';
import 'pomodoro_schedule.dart';

enum _ClockSetupStep { focus, breakTime }

/// Standalone Focus / Pomodoro timer screen (independent of App Limits).
///
/// Features:
/// - 2-step clock setup: set Focus minutes first, then set Break minutes on the
///   same clock with a distinct color theme (Indigo for Focus vs Teal for Break).
/// - "Skip break" checkbox to run uninterrupted focus without breaks.
/// - Entry point to the full-screen low-battery Flip Clock (`/clock`).
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  static const Color _focusAccent = Color(0xFF5E35B1); // Deep Purple / Indigo
  static const Color _breakAccent = Color(0xFF00897B); // Teal / Green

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
    final schedule = pomodoro.activeSchedule;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/clock'),
            icon: const Icon(Icons.flip_camera_android_outlined),
            label: const Text('Flip Clock'),
          ),
        ],
      ),
      body: schedule == null
          ? _buildSetupBody(context, pomodoro.lastFinishedSession)
          : _buildActiveBody(context, pomodoro, schedule),
    );
  }

  Widget _buildSetupBody(BuildContext context, FocusSession? lastFinished) {
    final isBreakStep = !_skipBreak && _setupStep == _ClockSetupStep.breakTime;
    final activeColor = isBreakStep ? _breakAccent : _focusAccent;
    final displayedMinutes = isBreakStep ? _breakMinutes : _focusMinutes;
    final presets = isBreakStep
        ? const <int>[5, 10, 15, 20, 30]
        : const <int>[15, 25, 45, 60, 90];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (lastFinished != null) ...[
          Card(
            child: ListTile(
              leading: Icon(
                lastFinished.status == FocusSessionStatus.completed
                    ? Icons.check_circle
                    : Icons.cancel_outlined,
              ),
              title: Text(
                '${lastFinished.subject} (${lastFinished.status.name})',
              ),
              subtitle: Text(
                '${lastFinished.focusMinutesDone} focus min logged',
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        // Step switcher showing Focus Clock vs Break Clock visually
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _focusAccent,
                  backgroundColor: !isBreakStep
                      ? _focusAccent.withValues(alpha: 0.14)
                      : null,
                  side: BorderSide(
                    color: _focusAccent,
                    width: !isBreakStep ? 2 : 1,
                  ),
                ),
                onPressed: () =>
                    setState(() => _setupStep = _ClockSetupStep.focus),
                icon: const Icon(Icons.bolt),
                label: Text('1. Focus (${_focusMinutes}m)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _skipBreak ? Colors.grey : _breakAccent,
                  backgroundColor: isBreakStep
                      ? _breakAccent.withValues(alpha: 0.14)
                      : null,
                  side: BorderSide(
                    color: _skipBreak ? Colors.grey : _breakAccent,
                    width: isBreakStep ? 2 : 1,
                  ),
                ),
                onPressed: _skipBreak
                    ? null
                    : () => setState(
                        () => _setupStep = _ClockSetupStep.breakTime,
                      ),
                icon: const Icon(Icons.coffee_outlined),
                label: Text(
                  _skipBreak ? '2. Break (Skipped)' : '2. Break (${_breakMinutes}m)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Circular Clock Dial (changes color between Focus and Break!)
        Center(
          child: Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: activeColor.withValues(alpha: 0.10),
              border: Border.all(color: activeColor, width: 6),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isBreakStep ? Icons.coffee_outlined : Icons.timer_outlined,
                  color: activeColor,
                  size: 28,
                ),
                const SizedBox(height: 4),
                Text(
                  isBreakStep ? 'BREAK CLOCK' : 'FOCUS CLOCK',
                  style: TextStyle(
                    color: activeColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${displayedMinutes.toString().padLeft(2, '0')}:00',
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    color: activeColor,
                    fontWeight: FontWeight.bold,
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
        const SizedBox(height: 12),
        // +/- minute adjustment row + quick preset chips
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: '-5 min',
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
              tooltip: '-1 min',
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
              tooltip: '+1 min',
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
              tooltip: '+5 min',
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
        const SizedBox(height: 12),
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
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        if (!_skipBreak && !isBreakStep) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: _breakAccent,
              side: const BorderSide(color: _breakAccent),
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

  Widget _buildActiveBody(
    BuildContext context,
    PomodoroState pomodoro,
    PomodoroSchedule schedule,
  ) {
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
    final phaseColor = isBreak ? _breakAccent : _focusAccent;
    final remainingMs = (current.endMs - nowMs).clamp(0, current.durationMs);
    final progress = current.durationMs == 0
        ? 1.0
        : ((nowMs - current.startMs) / current.durationMs).clamp(0.0, 1.0);
    final waitSeconds = pomodoro.remainingQuitWaitSeconds(nowMs);
    final canConfirm = pomodoro.canConfirmQuit(nowMs);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: phaseColor.withValues(alpha: 0.10),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isBreak ? Icons.coffee_outlined : Icons.bolt,
                      color: phaseColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _phaseLabel(current.phase).toUpperCase(),
                      style: TextStyle(
                        color: phaseColor,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  schedule.cycles > 1
                      ? '${schedule.subject} • Cycle ${current.cycleIndex} of ${schedule.cycles}'
                      : schedule.subject,
                ),
                const SizedBox(height: 20),
                Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: phaseColor, width: 6),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _formatRemaining(remainingMs),
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      color: phaseColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: progress,
                  color: phaseColor,
                ),
              ],
            ),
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
}
