import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/data/sessions_repository.dart';
import 'package:focusmeme/features/focus/clock_mode_controller.dart';
import 'package:focusmeme/features/focus/clock_screen.dart';
import 'package:focusmeme/features/focus/pomodoro_providers.dart';
import 'package:focusmeme/features/focus/pomodoro_schedule.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/native/blocker_channel.dart';
import 'package:focusmeme/native/blocker_models.dart';
import 'package:focusmeme/native/blocker_sync_service.dart';
import 'package:material_ui/material_ui.dart';

class _FakeWakeLockDriver implements WakeLockDriver {
  int enableCalls = 0;
  int disableCalls = 0;

  @override
  Future<void> enable() async {
    enableCalls++;
  }

  @override
  Future<void> disable() async {
    disableCalls++;
  }
}

class _RecordingBlockerChannel extends BlockerChannel {
  final List<NativeSyncPayload> payloads = <NativeSyncPayload>[];

  @override
  Future<void> sync(NativeSyncPayload payload) async {
    payloads.add(payload);
  }

  @override
  Future<BlockerStatus> status() async => const BlockerStatus.unavailable();
}

void main() {
  group('Clock mode helpers', () {
    test('durationUntilNextMinuteBoundary computes exact delay', () {
      expect(
        durationUntilNextMinuteBoundary(DateTime(2026, 12, 3, 14, 0, 0, 0)),
        const Duration(minutes: 1),
      );
      expect(
        durationUntilNextMinuteBoundary(DateTime(2026, 12, 3, 14, 0, 45, 500)),
        const Duration(seconds: 14, milliseconds: 500),
      );
      expect(
        durationUntilNextMinuteBoundary(DateTime(2026, 12, 3, 14, 0, 59, 999)),
        const Duration(milliseconds: 1),
      );
    });

    test('burnInAlignmentForTime shifts every 3 minutes', () {
      final t0 = DateTime.fromMillisecondsSinceEpoch(0);
      final t3 = DateTime.fromMillisecondsSinceEpoch(3 * 60000);
      expect(burnInAlignmentForTime(t0), isNot(burnInAlignmentForTime(t3)));
    });

    test('formatClockRemainingMinutes formats minutes and hours', () {
      expect(formatClockRemainingMinutes(0), '0 min');
      expect(formatClockRemainingMinutes(24 * 60000 + 1000), '25 min');
      expect(formatClockRemainingMinutes(65 * 60000), '1h 05m');
    });
  });

  group('ClockScreen', () {
    testWidgets(
      'pure black, wake lock lifecycle, tap reveals Exit button for 5s, blocker unaffected',
      (tester) async {
        final wakeLock = _FakeWakeLockDriver();
        final channel = _RecordingBlockerChannel();
        final syncService = BlockerSyncService(
          channel,
          debounceDuration: Duration.zero,
        );
        addTearDown(syncService.dispose);

        final stubSessions = StubSessionsRepository();
        addTearDown(stubSessions.dispose);

        final fixedNow = DateTime(2026, 12, 3, 14, 10, 0);
        final schedule = PomodoroSchedule.build(
          sessionId: 'sess-1',
          subject: 'Math',
          focusMin: 25,
          breakMin: 5,
          cycles: 2,
          startedAtMs: fixedNow.millisecondsSinceEpoch,
        );

        final controller = StreamController<DateTime>();
        addTearDown(controller.close);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              wakeLockDriverProvider.overrideWithValue(wakeLock),
              clockMinuteStreamProvider.overrideWith((ref) async* {
                yield fixedNow;
                yield* controller.stream;
              }),
              sessionsRepositoryProvider.overrideWithValue(stubSessions),
              blockerChannelProvider.overrideWithValue(channel),
              blockerSyncServiceProvider.overrideWithValue(syncService),
            ],
            child: const MaterialApp(home: ClockScreen()),
          ),
        );

        // Put an active Pomodoro schedule in state without clearing native sync.
        final element = tester.element(find.byType(ClockScreen));
        final container = ProviderScope.containerOf(element);
        container.read(pomodoroProvider.notifier).state = PomodoroState(
          activeSchedule: schedule,
        );
        await tester.pump();

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, Colors.black);
        expect(wakeLock.enableCalls, 1);
        expect(find.text('25 min'), findsOneWidget);
        expect(find.text('Focus • Math • 14:10'), findsOneWidget);
        expect(find.text('Exit Clock Mode'), findsNothing);

        // Tapping reveals the exit button, then hides it after 5 seconds.
        await tester.tap(find.byType(ClockScreen));
        await tester.pump();
        expect(find.text('Exit Clock Mode'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        expect(find.text('Exit Clock Mode'), findsNothing);

        // Entering/exiting Clock mode never pushes a clearing strictSchedule.
        expect(
          channel.payloads.where(
            (p) => p.includeStrictSchedule && p.strictSchedule == null,
          ),
          isEmpty,
        );

        // Unmounting disables wake lock.
        await tester.pumpWidget(const SizedBox.shrink());
        expect(wakeLock.disableCalls, 1);
      },
    );
  });
}
