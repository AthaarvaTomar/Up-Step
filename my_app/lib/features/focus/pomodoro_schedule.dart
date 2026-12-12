/// Phase type within a Pomodoro study schedule.
enum PomodoroPhaseType { focus, shortBreak, longBreak }

/// A single absolute-timestamp window in a [PomodoroSchedule].
class PomodoroWindow {
  const PomodoroWindow({
    required this.phase,
    required this.cycleIndex,
    required this.startMs,
    required this.endMs,
  });

  final PomodoroPhaseType phase;

  /// 1-based cycle number (`1..cycles`).
  final int cycleIndex;

  /// Inclusive start timestamp (UTC epoch milliseconds).
  final int startMs;

  /// Exclusive end timestamp (UTC epoch milliseconds).
  final int endMs;

  int get durationMs => (endMs - startMs).clamp(0, 1 << 62);

  bool contains(int nowMs) => nowMs >= startMs && nowMs < endMs;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'phase': phase.name,
      'cycleIndex': cycleIndex,
      'startMs': startMs,
      'endMs': endMs,
    };
  }

  factory PomodoroWindow.fromMap(Map<String, dynamic> map) {
    final rawPhase = (map['phase'] as String?) ?? 'focus';
    final phase = PomodoroPhaseType.values.firstWhere(
      (value) => value.name == rawPhase,
      orElse: () => PomodoroPhaseType.focus,
    );
    return PomodoroWindow(
      phase: phase,
      cycleIndex: (map['cycleIndex'] as num?)?.toInt() ?? 1,
      startMs: (map['startMs'] as num?)?.toInt() ?? 0,
      endMs: (map['endMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Full absolute-timestamp Pomodoro schedule owned by native storage so
/// killing the Flutter app never stops strict blocking (PRD section 4.3).
class PomodoroSchedule {
  const PomodoroSchedule({
    required this.sessionId,
    required this.subject,
    required this.focusMin,
    required this.breakMin,
    required this.longBreakMin,
    required this.cycles,
    required this.startedAtMs,
    required this.blockedPackages,
    required this.windows,
  });

  final String sessionId;
  final String subject;
  final int focusMin;
  final int breakMin;
  final int longBreakMin;
  final int cycles;
  final int startedAtMs;
  final List<String> blockedPackages;
  final List<PomodoroWindow> windows;

  /// Builds a full schedule starting at [startedAtMs].
  ///
  /// Inserts a [longBreakMin] break (default 15 min) after every 4th cycle,
  /// and a [breakMin] short break between other cycles — unless [skipBreak] is
  /// `true` or [breakMin] is `0`, in which case breaks are skipped completely.
  factory PomodoroSchedule.build({
    required String sessionId,
    required String subject,
    int focusMin = 25,
    int breakMin = 5,
    int longBreakMin = 15,
    int cycles = 4,
    bool skipBreak = false,
    required int startedAtMs,
    List<String> blockedPackages = const <String>[],
  }) {
    final safeFocus = focusMin.clamp(1, 180);
    final effectiveSkipBreak = skipBreak || breakMin <= 0;
    final safeBreak = effectiveSkipBreak ? 0 : breakMin.clamp(1, 60);
    final safeLongBreak = effectiveSkipBreak ? 0 : longBreakMin.clamp(1, 90);
    final safeCycles = cycles.clamp(1, 12);

    final windows = <PomodoroWindow>[];
    var cursor = startedAtMs;

    for (var cycle = 1; cycle <= safeCycles; cycle++) {
      final focusEnd = cursor + safeFocus * 60_000;
      windows.add(
        PomodoroWindow(
          phase: PomodoroPhaseType.focus,
          cycleIndex: cycle,
          startMs: cursor,
          endMs: focusEnd,
        ),
      );
      cursor = focusEnd;

      if (!effectiveSkipBreak && cycle < safeCycles) {
        final isLongBreak = cycle % 4 == 0;
        final breakDurationMin = isLongBreak ? safeLongBreak : safeBreak;
        final breakEnd = cursor + breakDurationMin * 60_000;
        windows.add(
          PomodoroWindow(
            phase: isLongBreak
                ? PomodoroPhaseType.longBreak
                : PomodoroPhaseType.shortBreak,
            cycleIndex: cycle,
            startMs: cursor,
            endMs: breakEnd,
          ),
        );
        cursor = breakEnd;
      }
    }

    return PomodoroSchedule(
      sessionId: sessionId,
      subject: subject.trim(),
      focusMin: safeFocus,
      breakMin: safeBreak,
      longBreakMin: safeLongBreak,
      cycles: safeCycles,
      startedAtMs: startedAtMs,
      blockedPackages: List<String>.unmodifiable(blockedPackages),
      windows: List<PomodoroWindow>.unmodifiable(windows),
    );
  }

  int get endAtMs => windows.isEmpty ? startedAtMs : windows.last.endMs;

  int get totalFocusMinutes => focusMin * cycles;

  DateTime get startedAt => DateTime.fromMillisecondsSinceEpoch(startedAtMs);

  /// Local calendar date (`yyyy-MM-dd`) of [startedAt], ensuring midnight-crossing
  /// sessions log under the date they started (PRD section 4.3).
  String get startedDateKey {
    final local = startedAt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  bool isCompleted(int nowMs) => nowMs >= endAtMs;

  PomodoroWindow? currentWindow(int nowMs) {
    for (final window in windows) {
      if (window.contains(nowMs)) return window;
    }
    return null;
  }

  bool isInFocusPhase(int nowMs) =>
      currentWindow(nowMs)?.phase == PomodoroPhaseType.focus;

  /// Total whole focus minutes completed up to [nowMs].
  int completedFocusMinutes(int nowMs) {
    var totalMs = 0;
    for (final window in windows) {
      if (window.phase != PomodoroPhaseType.focus) continue;
      if (nowMs <= window.startMs) continue;
      final effectiveEnd = nowMs < window.endMs ? nowMs : window.endMs;
      totalMs += (effectiveEnd - window.startMs).clamp(0, window.durationMs);
    }
    return totalMs ~/ 60_000;
  }

  /// Serializes both the native `BlockerStore` fields (`blockedPackages`,
  /// `focusWindows`) and full schedule metadata so the UI can recover after kill.
  Map<String, dynamic> toNativeMap() {
    return <String, dynamic>{
      'sessionId': sessionId,
      'subject': subject,
      'focusMin': focusMin,
      'breakMin': breakMin,
      'longBreakMin': longBreakMin,
      'cycles': cycles,
      'startedAtMs': startedAtMs,
      'blockedPackages': blockedPackages,
      'focusWindows': windows
          .where((w) => w.phase == PomodoroPhaseType.focus)
          .map(
            (w) => <String, dynamic>{'startMs': w.startMs, 'endMs': w.endMs},
          )
          .toList(growable: false),
      'windows': windows.map((w) => w.toMap()).toList(growable: false),
    };
  }

  /// Reconstructs a [PomodoroSchedule] from `BlockerStatus.strictSchedule`.
  static PomodoroSchedule? fromNativeMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final rawWindows = map['windows'];
    if (rawWindows is! List || rawWindows.isEmpty) return null;

    final windows = <PomodoroWindow>[];
    for (final item in rawWindows) {
      if (item is Map) {
        windows.add(
          PomodoroWindow.fromMap(
            item.map((k, v) => MapEntry(k.toString(), v)),
          ),
        );
      }
    }
    if (windows.isEmpty) return null;

    final rawPackages = map['blockedPackages'];
    final packages = <String>[];
    if (rawPackages is List) {
      for (final pkg in rawPackages) {
        final s = pkg?.toString().trim() ?? '';
        if (s.isNotEmpty) packages.add(s);
      }
    }

    return PomodoroSchedule(
      sessionId: (map['sessionId'] as String?) ?? '',
      subject: (map['subject'] as String?) ?? '',
      focusMin: (map['focusMin'] as num?)?.toInt() ?? 25,
      breakMin: (map['breakMin'] as num?)?.toInt() ?? 5,
      longBreakMin: (map['longBreakMin'] as num?)?.toInt() ?? 15,
      cycles: (map['cycles'] as num?)?.toInt() ?? 4,
      startedAtMs:
          (map['startedAtMs'] as num?)?.toInt() ?? windows.first.startMs,
      blockedPackages: List<String>.unmodifiable(packages),
      windows: List<PomodoroWindow>.unmodifiable(windows),
    );
  }
}
