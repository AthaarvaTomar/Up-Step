import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Abstraction over wake-lock control so tests can verify enable/disable calls.
abstract interface class WakeLockDriver {
  Future<void> enable();
  Future<void> disable();
}

/// Production wake-lock driver backed by `wakelock_plus`.
class WakelockPlusDriver implements WakeLockDriver {
  const WakelockPlusDriver();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {
      // Ignore on unsupported platforms/tests.
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {
      // Ignore on unsupported platforms/tests.
    }
  }
}

/// Provides the active [WakeLockDriver].
final wakeLockDriverProvider = Provider<WakeLockDriver>((ref) {
  return const WakelockPlusDriver();
});

/// Computes the exact delay from [now] until the next wall-clock minute boundary
/// (`:00.000`), always between `1 ms` and `60,000 ms`.
Duration durationUntilNextMinuteBoundary(DateTime now) {
  final elapsedInMinuteMs = now.second * 1000 + now.millisecond;
  final remainingMs = 60000 - elapsedInMinuteMs;
  return Duration(milliseconds: remainingMs <= 0 ? 60000 : remainingMs);
}

/// Emits [DateTime] immediately and then once at each minute boundary.
///
/// Updates once per minute (never per second) to minimize OLED/CPU battery draw
/// in Clock mode (M5).
Stream<DateTime> minuteBoundaryStream({
  DateTime Function()? now,
}) async* {
  final clock = now ?? DateTime.now;
  yield clock();

  while (true) {
    final delay = durationUntilNextMinuteBoundary(clock());
    await Future<void>.delayed(delay);
    yield clock();
  }
}

/// Riverpod stream of minute-boundary [DateTime] ticks while Clock mode is open.
final clockMinuteStreamProvider = StreamProvider.autoDispose<DateTime>((ref) {
  return minuteBoundaryStream();
});

/// Subtle alignment positions used to prevent OLED burn-in.
const List<Alignment> clockBurnInPositions = <Alignment>[
  Alignment(0.0, 0.0),
  Alignment(-0.14, -0.10),
  Alignment(0.14, -0.10),
  Alignment(0.14, 0.10),
  Alignment(-0.14, 0.10),
  Alignment(0.0, -0.16),
  Alignment(0.0, 0.16),
];

/// Returns a burn-in shift [Alignment] that steps every [shiftIntervalMinutes]
/// minutes (default 3 minutes).
Alignment burnInAlignmentForTime(
  DateTime time, {
  int shiftIntervalMinutes = 3,
}) {
  final totalMinutes = time.millisecondsSinceEpoch ~/ 60000;
  final bucket = totalMinutes ~/ shiftIntervalMinutes;
  return clockBurnInPositions[bucket % clockBurnInPositions.length];
}

/// Formats remaining focus milliseconds as a minute-granularity label
/// (e.g., `25 min`, `1h 05m`).
String formatClockRemainingMinutes(int remainingMs) {
  if (remainingMs <= 0) return '0 min';
  final totalMinutes = (remainingMs / 60000).ceil();
  if (totalMinutes < 60) {
    return '$totalMinutes min';
  }
  final hours = totalMinutes ~/ 60;
  final mins = (totalMinutes % 60).toString().padLeft(2, '0');
  return '${hours}h ${mins}m';
}
