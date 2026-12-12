import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/data/app_limit.dart';
import 'package:focusmeme/data/auth_providers.dart';
import 'package:focusmeme/data/focus_session.dart';
import 'package:focusmeme/data/limits_repository.dart';
import 'package:focusmeme/data/sessions_repository.dart';
import 'package:focusmeme/features/focus/focus_screen.dart';
import 'package:focusmeme/features/focus/pomodoro_providers.dart';
import 'package:focusmeme/features/focus/pomodoro_schedule.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/features/limits/limits_stream_provider.dart';
import 'package:focusmeme/native/blocker_channel.dart';
import 'package:focusmeme/native/blocker_models.dart';
import 'package:focusmeme/native/blocker_sync_service.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingFocusChannel extends BlockerChannel {
  _RecordingFocusChannel({this.initialStatus = const BlockerStatus.unavailable()})
    : super(isAndroidOverride: true);

  final BlockerStatus initialStatus;
  final List<NativeSyncPayload> syncedPayloads = <NativeSyncPayload>[];

  @override
  Future<BlockerStatus> status() async => initialStatus;

  @override
  Future<void> sync(NativeSyncPayload payload) async {
    syncedPayloads.add(payload);
  }
}

void main() {
  group('PomodoroSchedule', () {
    test('builds 4 cycles with long break after 4th and logs startedAt date', () {
      // 2026-12-02 23:50:00 local time -> crosses midnight!
      final startedAt = DateTime(2026, 12, 2, 23, 50).millisecondsSinceEpoch;
      final schedule = PomodoroSchedule.build(
        sessionId: 's1',
        subject: 'DSA',
        focusMin: 25,
        breakMin: 5,
        longBreakMin: 15,
        cycles: 5,
        startedAtMs: startedAt,
        blockedPackages: const ['com.instagram.android'],
      );

      // 5 focus + 3 short breaks + 1 long break (after cycle 4) = 9 windows.
      expect(schedule.windows.length, 9);
      expect(schedule.windows[7].phase, PomodoroPhaseType.longBreak);
      expect(schedule.windows[7].durationMs, 15 * 60_000);
      expect(schedule.startedDateKey, '2026-12-02');

      // Round-trips through native map for app-kill recovery.
      final restored = PomodoroSchedule.fromNativeMap(schedule.toNativeMap());
      expect(restored, isNotNull);
      expect(restored!.subject, 'DSA');
      expect(restored.windows.length, 9);
      expect(restored.blockedPackages, ['com.instagram.android']);
    });

    test('isInFocusPhase is true in focus and false in breaks', () {
      const startMs = 1_000_000;
      final schedule = PomodoroSchedule.build(
        sessionId: 's2',
        subject: 'OS',
        focusMin: 10,
        breakMin: 5,
        cycles: 2,
        startedAtMs: startMs,
      );

      expect(schedule.isInFocusPhase(startMs), isTrue);
      expect(schedule.isInFocusPhase(startMs + 10 * 60_000), isFalse);
      expect(schedule.isInFocusPhase(startMs + 15 * 60_000), isTrue);
      expect(schedule.isCompleted(startMs + 25 * 60_000), isTrue);
    });
  });

  group('PomodoroNotifier', () {
    test('enforces 10 s quit wait, logs broken session, and clears native', () async {
      final channel = _RecordingFocusChannel();
      final limitsRepo = StubLimitsRepository(
        initialLimits: const [
          AppLimit(
            packageName: 'com.instagram.android',
            limitMinutes: 0,
            focusOnly: true,
          ),
        ],
      );
      final sessionsRepo = StubSessionsRepository();
      addTearDown(() {
        limitsRepo.dispose();
        sessionsRepo.dispose();
      });

      final container = ProviderContainer(
        overrides: [
          authUidProvider.overrideWith((ref) async => 'uid-1'),
          limitsRepositoryProvider.overrideWithValue(limitsRepo),
          limitsStreamProvider.overrideWith(
            (ref) => limitsRepo.watchLimits('uid-1'),
          ),
          sessionsRepositoryProvider.overrideWithValue(sessionsRepo),
          blockerChannelProvider.overrideWithValue(channel),
          blockerSyncServiceProvider.overrideWith((ref) {
            final svc = BlockerSyncService(
              channel,
              debounceDuration: const Duration(milliseconds: 10),
            );
            ref.onDispose(svc.dispose);
            return svc;
          }),
        ],
      );
      addTearDown(container.dispose);

      final limitsSub = container.listen(limitsStreamProvider, (_, _) {});
      addTearDown(limitsSub.close);
      await container.read(limitsStreamProvider.future);
      const startMs = 1_700_000_000_000;

      await container
          .read(pomodoroProvider.notifier)
          .startSession(
            subject: 'Math',
            focusMin: 25,
            breakMin: 5,
            cycles: 2,
            nowMsOverride: startMs,
          );

      expect(container.read(pomodoroProvider).isActive, isTrue);
      expect(channel.syncedPayloads.last.includeStrictSchedule, isTrue);
      expect(
        channel.syncedPayloads.last.strictSchedule?['blockedPackages'],
        isEmpty,
      );

      // Request quit 5 minutes into focus, then try confirming after only 5 s.
      const quitTapMs = startMs + 5 * 60_000;
      container.read(pomodoroProvider.notifier).requestQuit(nowMsOverride: quitTapMs);
      await container
          .read(pomodoroProvider.notifier)
          .confirmQuit(nowMsOverride: quitTapMs + 5_000);

      // Still active because 10 s have not elapsed.
      expect(container.read(pomodoroProvider).isActive, isTrue);

      // Confirm after 10 s have elapsed -> broken with 5 focus minutes done.
      await container
          .read(pomodoroProvider.notifier)
          .confirmQuit(nowMsOverride: quitTapMs + 10_000);

      final state = container.read(pomodoroProvider);
      expect(state.isActive, isFalse);
      expect(state.lastFinishedSession?.status, FocusSessionStatus.broken);
      expect(state.lastFinishedSession?.focusMinutesDone, 5);
      expect(channel.syncedPayloads.last.includeStrictSchedule, isTrue);
      expect(channel.syncedPayloads.last.strictSchedule, isNull);
    });

    test('recovers active schedule from native status after app kill', () async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final existing = PomodoroSchedule.build(
        sessionId: 'recovered',
        subject: 'Physics',
        focusMin: 25,
        breakMin: 5,
        cycles: 2,
        startedAtMs: nowMs - 60_000,
        blockedPackages: const ['com.google.android.youtube'],
      );

      final channel = _RecordingFocusChannel(
        initialStatus: BlockerStatus(
          accessibilityEnabled: true,
          usageAccessGranted: true,
          batteryOptimizationIgnored: true,
          serviceRunning: true,
          strictSchedule: existing.toNativeMap(),
        ),
      );

      final container = ProviderContainer(
        overrides: [blockerChannelProvider.overrideWithValue(channel)],
      );
      addTearDown(container.dispose);

      container.read(pomodoroProvider);
      await pumpEventQueue();

      final recovered = container.read(pomodoroProvider).activeSchedule;
      expect(recovered, isNotNull);
      expect(recovered!.subject, 'Physics');
    });
  });

  group('FocusScreen', () {
    testWidgets('starts session and displays derived timer', (
      WidgetTester tester,
    ) async {
      final channel = _RecordingFocusChannel();
      final fixedNow = DateTime(2026, 12, 2, 12, 0).millisecondsSinceEpoch;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            blockerChannelProvider.overrideWithValue(channel),
            pomodoroNowProvider.overrideWith((ref) => Stream.value(fixedNow)),
          ],
          child: const MaterialApp(home: FocusScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FOCUS CLOCK'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next: Set Break Time'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(find.text('BREAK CLOCK'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('Quit'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    test('skipBreak omits all break windows', () {
      final schedule = PomodoroSchedule.build(
        sessionId: 'skip_1',
        subject: 'Coding',
        focusMin: 45,
        breakMin: 10,
        cycles: 2,
        skipBreak: true,
        startedAtMs: 1000,
      );

      expect(
        schedule.windows.every((w) => w.phase == PomodoroPhaseType.focus),
        isTrue,
      );
      expect(schedule.windows.length, 2);
    });
  });
}
