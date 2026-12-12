import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/adaptive/layout_breakpoints.dart';
import 'clock_mode_controller.dart';
import 'pomodoro_providers.dart';
import 'pomodoro_schedule.dart';

/// Low-battery full-screen Flip Clock mode with distinct mobile vs widescreen
/// desktop split-flap proportions.
///
/// - Pure black (`#000000`) background, dim split-flap digit cards.
/// - Updates once per minute on minute boundaries via [clockMinuteStreamProvider].
/// - Shifts layout slightly every 3 minutes to prevent OLED burn-in.
/// - Distinct dim tint between Focus (indigo) and Break (teal) phases.
class ClockScreen extends ConsumerStatefulWidget {
  const ClockScreen({super.key});

  @override
  ConsumerState<ClockScreen> createState() => _ClockScreenState();
}

class _ClockScreenState extends ConsumerState<ClockScreen> {
  static const Color _idleDimText = Color(0xFFA3A3A3);
  static const Color _focusDimText = Color(0xFF9F8FEF);
  static const Color _breakDimText = Color(0xFF4FD1C5);
  static const Color _secondaryDimText = Color(0xFF666666);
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
    final isDesktop = AdaptiveLayout.isDesktop(context);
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
    const leftUnitLabel = 'HR';
    const rightUnitLabel = 'MIN';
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

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _exitClockMode,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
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
                              isDesktop: isDesktop,
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isDesktop ? 18 : 10,
                              ),
                              child: Text(
                                ':',
                                style: TextStyle(
                                  fontSize: isDesktop ? 76 : 48,
                                  fontWeight: FontWeight.w300,
                                  color: digitColor.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                            _FlipClockTile(
                              digits: rightFlipDigits,
                              unitLabel: rightUnitLabel,
                              digitColor: digitColor,
                              isDesktop: isDesktop,
                            ),
                          ],
                        ),
                        SizedBox(height: isDesktop ? 22 : 14),
                        Text(
                          primarySummary,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontSize: isDesktop ? 22 : null,
                                color: digitColor,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          secondaryText,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontSize: isDesktop ? 15 : null,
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
        ),
      ),
    );
  }
}

/// Low-power split-flap style card scaled per form factor (compact mobile card
/// vs large widescreen studio desk-clock flap).
class _FlipClockTile extends StatelessWidget {
  const _FlipClockTile({
    required this.digits,
    required this.unitLabel,
    required this.digitColor,
    required this.isDesktop,
  });

  final String digits;
  final String unitLabel;
  final Color digitColor;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final width = isDesktop ? 196.0 : 118.0;
    final height = isDesktop ? 216.0 : 132.0;
    final radius = isDesktop ? 22.0 : 14.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF111113),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFF242429), width: 1.3),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: height * 0.5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0A0A0C),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(radius - 1),
                ),
              ),
            ),
          ),
          Text(
            digits,
            style: TextStyle(
              fontSize: isDesktop ? 108 : 64,
              height: 1.0,
              fontWeight: FontWeight.w700,
              letterSpacing: isDesktop ? 4 : 2,
              color: digitColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            child: Container(
              height: isDesktop ? 3.5 : 2.5,
              color: Colors.black,
            ),
          ),
          Positioned(
            bottom: isDesktop ? 10 : 6,
            right: isDesktop ? 14 : 10,
            child: Text(
              unitLabel,
              style: TextStyle(
                fontSize: isDesktop ? 12 : 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: const Color(0xFF4E4E55),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
