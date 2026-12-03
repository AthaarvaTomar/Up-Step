import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'clock_mode_controller.dart';
import 'pomodoro_providers.dart';
import 'pomodoro_schedule.dart';

/// Low-battery full-screen Clock mode (M5).
///
/// - Pure black (`#000000`) background, dim text, no animations.
/// - Updates only on minute boundaries via [clockMinuteStreamProvider].
/// - Shifts layout slightly every few minutes to prevent OLED burn-in.
/// - Keeps wake lock active via [wakeLockDriverProvider] while visible.
/// - Leaves native Android blocking (`FocusBlockerService`) completely unaffected.
class ClockScreen extends ConsumerStatefulWidget {
  const ClockScreen({super.key});

  @override
  ConsumerState<ClockScreen> createState() => _ClockScreenState();
}

class _ClockScreenState extends ConsumerState<ClockScreen> {
  static const Color _primaryDimText = Color(0xFF9E9E9E);
  static const Color _secondaryDimText = Color(0xFF5C5C5C);
  static const Duration _controlsVisibleDuration = Duration(seconds: 5);

  WakeLockDriver? _wakeLock;
  Timer? _hideControlsTimer;
  bool _showExitButton = false;

  @override
  void initState() {
    super.initState();
    _wakeLock = ref.read(wakeLockDriverProvider);
    unawaited(_wakeLock?.enable());
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    unawaited(_wakeLock?.disable());
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  void _onScreenTap() {
    _hideControlsTimer?.cancel();
    setState(() {
      _showExitButton = true;
    });
    _hideControlsTimer = Timer(_controlsVisibleDuration, () {
      if (!mounted) return;
      setState(() {
        _showExitButton = false;
      });
    });
  }

  void _exitClockMode() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/focus');
    }
  }

  String _formatWallClock(DateTime now) {
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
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
    final now = ref.watch(clockMinuteStreamProvider).value ?? DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final pomodoro = ref.watch(pomodoroProvider);
    final schedule = pomodoro.activeSchedule;

    if (schedule != null && schedule.isCompleted(nowMs)) {
      Future.microtask(
        () => ref
            .read(pomodoroProvider.notifier)
            .completeIfFinished(nowMsOverride: nowMs),
      );
    }

    final alignment = burnInAlignmentForTime(now);
    final wallClock = _formatWallClock(now);

    String primaryText = wallClock;
    String secondaryText = 'No active focus session';

    if (schedule != null && !schedule.isCompleted(nowMs)) {
      final current = schedule.currentWindow(nowMs) ?? schedule.windows.last;
      final remainingMs = (current.endMs - nowMs).clamp(0, current.durationMs);
      primaryText = formatClockRemainingMinutes(remainingMs);
      secondaryText =
          '${_phaseLabel(current.phase)} • ${schedule.subject} • $wallClock';
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onScreenTap,
        child: SafeArea(
          child: Stack(
            children: [
              Align(
                alignment: alignment,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      primaryText,
                      style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        color: _primaryDimText,
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      secondaryText,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: _secondaryDimText,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              if (_showExitButton)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 32),
                    child: OutlinedButton(
                      onPressed: _exitClockMode,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _primaryDimText,
                        side: const BorderSide(color: _secondaryDimText),
                      ),
                      child: const Text('Exit Clock Mode'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
