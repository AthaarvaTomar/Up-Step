import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_providers.dart';
import '../../data/focus_session.dart';
import '../../native/blocker_models.dart';
import '../focus/pomodoro_providers.dart';
import '../limits/limit_rules.dart';
import '../limits/limits_providers.dart';

/// Streams all saved Pomodoro sessions for the signed-in user (newest first).
final sessionsStreamProvider = StreamProvider<List<FocusSession>>((ref) async* {
  final repo = ref.watch(sessionsRepositoryProvider);
  var uid = 'local';
  try {
    uid = await ref.watch(authUidProvider.future);
  } catch (_) {
    // Fall back to local uid if Firebase Auth is offline/unavailable.
  }
  yield* repo.watchSessions(uid);
});

/// Pulls today's per-app usage and block attempt counts from native Android,
/// refreshing automatically whenever the app resumes.
final nativeUsageStatsProvider = FutureProvider<NativeUsageStats>((ref) {
  final listener = AppLifecycleListener(
    onResume: () => ref.invalidateSelf(),
  );
  ref.onDispose(listener.dispose);
  return ref.watch(blockerChannelProvider).getUsageStats();
});

/// Aggregated daily progress and streak summary for the Home screen (M7).
class DailyStatsSummary {
  const DailyStatsSummary({
    required this.streakDays,
    required this.todayCompletedCount,
    required this.todayBrokenCount,
    required this.todayFocusMinutesBySubject,
    required this.recentSessions,
  });

  const DailyStatsSummary.empty()
    : streakDays = 0,
      todayCompletedCount = 0,
      todayBrokenCount = 0,
      todayFocusMinutesBySubject = const <String, int>{},
      recentSessions = const <FocusSession>[];

  final int streakDays;
  final int todayCompletedCount;
  final int todayBrokenCount;
  final Map<String, int> todayFocusMinutesBySubject;
  final List<FocusSession> recentSessions;
}

class _DaySessionCounts {
  int completed = 0;
  int broken = 0;

  bool get isStreakOk => completed >= 1 && broken == 0;
}

/// Computes the current streak in days (M7):
/// a day counts iff at least one session is `completed` and none is `broken`.
///
/// If today has any `broken` session, the streak is `0`. If today has no
/// sessions yet, counting starts from yesterday so an existing streak stays
/// intact until today's outcome is decided.
int computeStreakDays(List<FocusSession> sessions, {DateTime? now}) {
  if (sessions.isEmpty) return 0;

  final byDay = <String, _DaySessionCounts>{};
  for (final session in sessions) {
    final key = localDateKey(session.startedAt.toLocal());
    final counts = byDay.putIfAbsent(key, _DaySessionCounts.new);
    if (session.status == FocusSessionStatus.completed) {
      counts.completed++;
    } else {
      counts.broken++;
    }
  }

  final current = now ?? DateTime.now();
  var cursor = DateTime(current.year, current.month, current.day);
  final todayCounts = byDay[localDateKey(cursor)];

  if (todayCounts != null && todayCounts.broken > 0) {
    return 0;
  }
  if (todayCounts == null || !todayCounts.isStreakOk) {
    cursor = cursor.subtract(const Duration(days: 1));
  }

  var streak = 0;
  while (true) {
    final counts = byDay[localDateKey(cursor)];
    if (counts == null || !counts.isStreakOk) {
      break;
    }
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  return streak;
}

/// Summarizes [sessions] for today and computes the current streak.
DailyStatsSummary summarizeDailyStats(
  List<FocusSession> sessions, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final todayKey = localDateKey(current);

  var completedToday = 0;
  var brokenToday = 0;
  final focusBySubject = <String, int>{};

  for (final session in sessions) {
    final sessionKey = localDateKey(session.startedAt.toLocal());
    if (sessionKey != todayKey) continue;

    if (session.status == FocusSessionStatus.completed) {
      completedToday++;
    } else {
      brokenToday++;
    }

    if (session.focusMinutesDone > 0) {
      final subject = session.subject.trim().isEmpty
          ? 'Focus'
          : session.subject.trim();
      focusBySubject[subject] =
          (focusBySubject[subject] ?? 0) + session.focusMinutesDone;
    }
  }

  final sortedRecent = List<FocusSession>.from(sessions)
    ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  return DailyStatsSummary(
    streakDays: computeStreakDays(sessions, now: current),
    todayCompletedCount: completedToday,
    todayBrokenCount: brokenToday,
    todayFocusMinutesBySubject: Map<String, int>.unmodifiable(focusBySubject),
    recentSessions: List<FocusSession>.unmodifiable(
      sortedRecent.take(10),
    ),
  );
}

/// Live daily stats and streak derived from [sessionsStreamProvider].
final dailyStatsProvider = Provider<DailyStatsSummary>((ref) {
  final sessions =
      ref.watch(sessionsStreamProvider).value ?? const <FocusSession>[];
  return summarizeDailyStats(sessions);
});
