import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_limit.dart';
import '../../data/auth_providers.dart';
import '../../data/focus_session.dart';
import '../../data/sessions_repository.dart';
import '../limits/limits_providers.dart';
import '../limits/limits_stream_provider.dart';
import 'pomodoro_schedule.dart';

/// Provides the active [SessionsRepository] implementation.
///
/// Currently returns [StubSessionsRepository] until you implement
/// `FirestoreSessionsRepository` in M4.
/// TODO [ME]: Swap to `return FirestoreSessionsRepository(FirebaseFirestore.instance);`
final sessionsRepositoryProvider = Provider<SessionsRepository>((ref) {
  final stub = StubSessionsRepository();
  ref.onDispose(stub.dispose);
  return stub;
});

/// Emits the current epoch time (ms) every second while watched.
///
/// Used only to trigger UI rebuilds; remaining time is always derived from
/// `now` vs the schedule's absolute timestamps (PRD section 4.3).
final pomodoroNowProvider = StreamProvider.autoDispose<int>((ref) async* {
  yield DateTime.now().millisecondsSinceEpoch;
  yield* Stream<int>.periodic(
    const Duration(seconds: 1),
    (_) => DateTime.now().millisecondsSinceEpoch,
  );
});

/// State exposed by [PomodoroNotifier].
class PomodoroState {
  const PomodoroState({
    this.activeSchedule,
    this.quitRequestedAtMs,
    this.lastFinishedSession,
    this.isSaving = false,
  });

  final PomodoroSchedule? activeSchedule;
  final int? quitRequestedAtMs;
  final FocusSession? lastFinishedSession;
  final bool isSaving;

  static const int quitWaitSeconds = 10;

  bool get isActive => activeSchedule != null;

  int remainingQuitWaitSeconds(int nowMs) {
    final requestedAt = quitRequestedAtMs;
    if (requestedAt == null) return quitWaitSeconds;
    final elapsedSec = ((nowMs - requestedAt) / 1000).floor();
    return (quitWaitSeconds - elapsedSec).clamp(0, quitWaitSeconds);
  }

  bool canConfirmQuit(int nowMs) =>
      quitRequestedAtMs != null && remainingQuitWaitSeconds(nowMs) == 0;

  PomodoroState copyWith({
    PomodoroSchedule? activeSchedule,
    bool clearActiveSchedule = false,
    int? quitRequestedAtMs,
    bool clearQuitRequest = false,
    FocusSession? lastFinishedSession,
    bool clearLastFinished = false,
    bool? isSaving,
  }) {
    return PomodoroState(
      activeSchedule: clearActiveSchedule
          ? null
          : (activeSchedule ?? this.activeSchedule),
      quitRequestedAtMs: clearQuitRequest
          ? null
          : (quitRequestedAtMs ?? this.quitRequestedAtMs),
      lastFinishedSession: clearLastFinished
          ? null
          : (lastFinishedSession ?? this.lastFinishedSession),
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// Manages starting, recovering, quitting (with 10 s friction), and completing
/// Pomodoro study sessions.
///
/// Pushes the absolute-timestamp schedule to native Android via
/// [blockerSyncServiceProvider] so strict blocking survives app kill (PRD 4.3).
class PomodoroNotifier extends Notifier<PomodoroState> {
  @override
  PomodoroState build() {
    unawaited(_restoreFromNative());
    return const PomodoroState();
  }

  Future<void> _restoreFromNative() async {
    try {
      final status = await ref.read(blockerChannelProvider).status();
      final restored = PomodoroSchedule.fromNativeMap(status.strictSchedule);
      if (restored == null) return;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (restored.isCompleted(nowMs)) {
        await _finishSchedule(
          restored,
          status: FocusSessionStatus.completed,
          focusMinutesDone: restored.totalFocusMinutes,
        );
      } else {
        state = state.copyWith(activeSchedule: restored);
      }
    } catch (_) {
      // Ignore recovery errors on unsupported platforms.
    }
  }

  /// Starts a new Pomodoro session and pushes its schedule to native storage.
  Future<void> startSession({
    required String subject,
    int focusMin = 25,
    int breakMin = 5,
    int cycles = 4,
    int longBreakMin = 15,
    int? nowMsOverride,
  }) async {
    final nowMs = nowMsOverride ?? DateTime.now().millisecondsSinceEpoch;
    final limits = ref.read(limitsStreamProvider).value ?? const <AppLimit>[];
    final blockedPackages = limits
        .where((limit) => limit.focusOnly || limit.limitMinutes > 0)
        .map((limit) => limit.packageName)
        .toList(growable: false);

    final schedule = PomodoroSchedule.build(
      sessionId: 'session_$nowMs',
      subject: subject.trim().isEmpty ? 'Study' : subject.trim(),
      focusMin: focusMin,
      breakMin: breakMin,
      longBreakMin: longBreakMin,
      cycles: cycles,
      startedAtMs: nowMs,
      blockedPackages: blockedPackages,
    );

    final syncService = ref.read(blockerSyncServiceProvider)
      ..updateStrictSchedule(schedule.toNativeMap());
    await syncService.flushNow();

    state = state.copyWith(
      activeSchedule: schedule,
      clearQuitRequest: true,
      clearLastFinished: true,
    );
  }

  /// Starts the 10-second quit-early friction timer (PRD section 4.3).
  void requestQuit({int? nowMsOverride}) {
    if (!state.isActive) return;
    final nowMs = nowMsOverride ?? DateTime.now().millisecondsSinceEpoch;
    state = state.copyWith(quitRequestedAtMs: nowMs);
  }

  /// Cancels an in-progress quit request and keeps the session running.
  void cancelQuit() {
    state = state.copyWith(clearQuitRequest: true);
  }

  /// Confirms quitting early once the 10-second wait has elapsed.
  Future<void> confirmQuit({int? nowMsOverride}) async {
    final schedule = state.activeSchedule;
    if (schedule == null) return;
    final nowMs = nowMsOverride ?? DateTime.now().millisecondsSinceEpoch;
    if (!state.canConfirmQuit(nowMs)) return;

    await _finishSchedule(
      schedule,
      status: FocusSessionStatus.broken,
      focusMinutesDone: schedule.completedFocusMinutes(nowMs),
    );
  }

  /// Marks the active schedule completed once [nowMs] passes `endAtMs`.
  Future<void> completeIfFinished({int? nowMsOverride}) async {
    final schedule = state.activeSchedule;
    if (schedule == null || state.isSaving) return;
    final nowMs = nowMsOverride ?? DateTime.now().millisecondsSinceEpoch;
    if (!schedule.isCompleted(nowMs)) return;

    await _finishSchedule(
      schedule,
      status: FocusSessionStatus.completed,
      focusMinutesDone: schedule.totalFocusMinutes,
    );
  }

  Future<void> _finishSchedule(
    PomodoroSchedule schedule, {
    required FocusSessionStatus status,
    required int focusMinutesDone,
  }) async {
    state = state.copyWith(isSaving: true);

    final syncService = ref.read(blockerSyncServiceProvider)
      ..updateStrictSchedule(null);
    await syncService.flushNow();

    final session = FocusSession(
      id: schedule.sessionId.isNotEmpty
          ? schedule.sessionId
          : 'session_${schedule.startedAtMs}',
      subject: schedule.subject,
      focusMin: schedule.focusMin,
      breakMin: schedule.breakMin,
      cycles: schedule.cycles,
      startedAt: schedule.startedAt,
      status: status,
      focusMinutesDone: focusMinutesDone,
    );

    try {
      String uid = 'local';
      try {
        uid = await ref.read(authUidProvider.future);
      } catch (_) {}
      await ref.read(sessionsRepositoryProvider).saveSession(uid, session);
    } catch (_) {
      // Local-first: native schedule is already cleared even if Firestore fails.
    }

    state = PomodoroState(lastFinishedSession: session);
  }
}

/// Exposes [PomodoroNotifier] for the Focus screen.
final pomodoroProvider = NotifierProvider<PomodoroNotifier, PomodoroState>(
  PomodoroNotifier.new,
);
