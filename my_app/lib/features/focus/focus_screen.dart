import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/focus_session.dart';
import 'pomodoro_providers.dart';
import 'pomodoro_schedule.dart';

/// Basic stock Material 3 Focus screen (M4).
///
/// Derives remaining time and progress from `now` vs the schedule's absolute
/// timestamps rather than a ticking counter (PRD section 4.3).
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  final _subjectController = TextEditingController(text: 'Study');
  final _focusController = TextEditingController(text: '25');
  final _breakController = TextEditingController(text: '5');
  final _cyclesController = TextEditingController(text: '4');

  @override
  void dispose() {
    _subjectController.dispose();
    _focusController.dispose();
    _breakController.dispose();
    _cyclesController.dispose();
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
        return 'Focus';
      case PomodoroPhaseType.shortBreak:
        return 'Short Break';
      case PomodoroPhaseType.longBreak:
        return 'Long Break';
    }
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
            icon: const Icon(Icons.nightlight_round),
            label: const Text('Clock mode'),
          ),
        ],
      ),
      body: schedule == null
          ? _buildIdleBody(context, pomodoro.lastFinishedSession)
          : _buildActiveBody(context, pomodoro, schedule),
    );
  }

  Widget _buildIdleBody(BuildContext context, FocusSession? lastFinished) {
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
          const SizedBox(height: 16),
        ],
        TextField(
          controller: _subjectController,
          decoration: const InputDecoration(
            labelText: 'Subject',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _focusController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Focus (min)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _breakController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Break (min)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _cyclesController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Cycles',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () {
            final focusMin = int.tryParse(_focusController.text.trim()) ?? 25;
            final breakMin = int.tryParse(_breakController.text.trim()) ?? 5;
            final cycles = int.tryParse(_cyclesController.text.trim()) ?? 4;
            ref
                .read(pomodoroProvider.notifier)
                .startSession(
                  subject: _subjectController.text,
                  focusMin: focusMin,
                  breakMin: breakMin,
                  cycles: cycles,
                );
          },
          child: const Text('Start'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => context.push('/clock'),
          icon: const Icon(Icons.nightlight_round),
          label: const Text('Open Clock mode'),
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
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  schedule.subject,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_phaseLabel(current.phase)} • '
                  'Cycle ${current.cycleIndex} of ${schedule.cycles}',
                ),
                const SizedBox(height: 16),
                Text(
                  _formatRemaining(remainingMs),
                  style: Theme.of(context).textTheme.displayMedium,
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: progress),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => context.push('/clock'),
          icon: const Icon(Icons.nightlight_round),
          label: const Text('Clock mode'),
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
