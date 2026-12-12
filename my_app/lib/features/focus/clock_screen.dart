import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'clock_mode_controller.dart';
import 'pomodoro_providers.dart';
import 'pomodoro_schedule.dart';

/// Low-battery full-screen Flip Clock mode.
///
/// - Pure black (`#000000`) background, dim split-flap digit cards, no animations.
/// - Updates once per minute on minute boundaries via [clockMinuteStreamProvider].
/// - Shifts layout slightly every 3 minutes to prevent OLED burn-in.
/// - Distinct dim tint between Focus (indigo) and Break (teal) phases.
class ClockScreen extends ConsumerStatefulWidget {
  const ClockScreen({super.key});

  @override
  ConsumerState<ClockScreen> createState() => _ClockScreenState();
}

class _ClockScreenState extends ConsumerState<ClockScreen> {
  static const Color _idleDimText = Color(0xFF9E9E9E);
  static const Color _focusDimText = Color(0xFF9575CD);
  static const Color _breakDimText = Color(0xFF4DB6AC);
  static const Color _secondaryDimText = Color(0xFF616161);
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

    var leftFlipDigits = now.hour.toString().padLeft(2, '0');
    var rightFlipDigits = now.minute.toString().padLeft(2, '0');
    var leftUnitLabel = 'HR';
    var rightUnitLabel = 'MIN';
    var primarySummary = wallClock;
    var secondaryText = 'No active focus session';
    var digitColor = _idleDimText;

    if (schedule != null && !schedule.isCompleted(nowMs)) {
      final current = schedule.currentWindow(nowMs) ?? schedule.windows.last;
      final isBreak = current.phase != PomodoroPhaseType.focus;
      digitColor = isBreak ? _breakDimText : _focusDimText;

      final remainingMs = (current.endMs - nowMs).clamp(0, current.durationMs);
      final totalRemainingMin = (remainingMs / 60000).ceil();
      final remHours = totalRemainingMin ~/ 60;
      final remMins = totalRemainingMin % 60;

      leftFlipDigits = remHours.toString().padLeft(2, '0');
      rightFlipDigits = remMins.toString().padLeft(2, '0');
      primarySummary = formatClockRemainingMinutes(remainingMs);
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
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _FlipClockTile(
                          digits: leftFlipDigits,
                          unitLabel: leftUnitLabel,
                          digitColor: digitColor,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            ':',
                            style: TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w300,
                              color: digitColor.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                        _FlipClockTile(
                          digits: rightFlipDigits,
                          unitLabel: rightUnitLabel,
                          digitColor: digitColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      primarySummary,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: digitColor,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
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
                        foregroundColor: _idleDimText,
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

/// Low-power split-flap style card rendered statically on minute boundaries.
class _FlipClockTile extends StatelessWidget {
  const _FlipClockTile({
    required this.digits,
    required this.unitLabel,
    required this.digitColor,
  });

  final String digits;
  final String unitLabel;
  final Color digitColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 118,
      height: 132,
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF262626), width: 1.2),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Slight darker lower flap for split-card depth
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 65,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0B0B0B),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(13),
                ),
              ),
            ),
          ),
          Text(
            digits,
            style: TextStyle(
              fontSize: 64,
              height: 1.0,
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
              color: digitColor,
            ),
          ),
          // Horizontal split-flap seam across the middle
          Positioned(
            left: 0,
            right: 0,
            child: Container(
              height: 2.5,
              color: Colors.black,
            ),
          ),
          Positioned(
            bottom: 6,
            right: 10,
            child: Text(
              unitLabel,
              style: const TextStyle(
                fontSize: 10,
                letterSpacing: 1.1,
                color: Color(0xFF4A4A4A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
