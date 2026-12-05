import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/app/home_screen.dart';
import 'package:focusmeme/data/app_limit.dart';
import 'package:focusmeme/data/focus_session.dart';
import 'package:focusmeme/features/limits/limit_rules.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/features/limits/limits_screen.dart';
import 'package:focusmeme/features/limits/limits_stream_provider.dart';
import 'package:focusmeme/features/onboarding/permissions_provider.dart';
import 'package:focusmeme/features/stats/stats_providers.dart';
import 'package:focusmeme/native/blocker_models.dart';
import 'package:focusmeme/native/installed_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Raise-tomorrow limit rules', () {
    final today = DateTime(2026, 12, 3, 14, 0);

    test('lowering applies immediately and clears pending fields', () {
      const existing = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 30,
        pendingMinutes: 45,
        pendingFrom: '2026-12-04',
      );
      const proposed = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 15,
      );

      final result = applyLimitEditRule(existing, proposed, now: today);
      expect(result.limitMinutes, 15);
      expect(result.pendingMinutes, isNull);
      expect(result.pendingRemove, isNull);
      expect(result.pendingFrom, isNull);
    });

    test('raising schedules pendingMinutes for tomorrow', () {
      const existing = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 20,
      );
      const proposed = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 45,
      );

      final result = applyLimitEditRule(existing, proposed, now: today);
      expect(result.limitMinutes, 20);
      expect(result.pendingMinutes, 45);
      expect(result.pendingFrom, '2026-12-04');
    });

    test('deleting schedules pendingRemove for tomorrow', () {
      const existing = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 20,
      );

      final result = applyLimitDeleteRule(existing, now: today);
      expect(result.limitMinutes, 20);
      expect(result.pendingRemove, isTrue);
      expect(result.pendingFrom, '2026-12-04');
    });

    test('resolvePendingLimitForDate applies raise or removal at midnight', () {
      const pendingRaise = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 20,
        pendingMinutes: 45,
        pendingFrom: '2026-12-04',
      );
      expect(
        resolvePendingLimitForDate(pendingRaise, now: DateTime(2026, 12, 3)),
        pendingRaise,
      );
      final raised = resolvePendingLimitForDate(
        pendingRaise,
        now: DateTime(2026, 12, 4),
      );
      expect(raised?.limitMinutes, 45);
      expect(raised?.pendingMinutes, isNull);

      const pendingDelete = AppLimit(
        packageName: 'com.example.ig',
        limitMinutes: 20,
        pendingRemove: true,
        pendingFrom: '2026-12-04',
      );
      expect(
        resolvePendingLimitForDate(pendingDelete, now: DateTime(2026, 12, 4)),
        isNull,
      );
    });
  });

  group('Streak & daily stats', () {
    test('counts consecutive days with >=1 completed and 0 broken', () {
      final now = DateTime(2026, 12, 3, 18, 0);
      final sessions = <FocusSession>[
        FocusSession(
          id: '1',
          subject: 'Math',
          focusMin: 25,
          breakMin: 5,
          cycles: 1,
          startedAt: DateTime(2026, 12, 3, 10, 0),
          status: FocusSessionStatus.completed,
          focusMinutesDone: 25,
        ),
        FocusSession(
          id: '2',
          subject: 'CS',
          focusMin: 25,
          breakMin: 5,
          cycles: 1,
          startedAt: DateTime(2026, 12, 2, 11, 0),
          status: FocusSessionStatus.completed,
          focusMinutesDone: 25,
        ),
        FocusSession(
          id: '3',
          subject: 'CS',
          focusMin: 25,
          breakMin: 5,
          cycles: 1,
          startedAt: DateTime(2026, 12, 1, 11, 0),
          status: FocusSessionStatus.broken,
          focusMinutesDone: 10,
        ),
      ];

      expect(computeStreakDays(sessions, now: now), 2);
    });

    test('broken session today resets streak to 0', () {
      final now = DateTime(2026, 12, 3, 18, 0);
      final sessions = <FocusSession>[
        FocusSession(
          id: '1',
          subject: 'Math',
          focusMin: 25,
          breakMin: 5,
          cycles: 1,
          startedAt: DateTime(2026, 12, 3, 10, 0),
          status: FocusSessionStatus.broken,
          focusMinutesDone: 5,
        ),
        FocusSession(
          id: '2',
          subject: 'CS',
          focusMin: 25,
          breakMin: 5,
          cycles: 1,
          startedAt: DateTime(2026, 12, 2, 11, 0),
          status: FocusSessionStatus.completed,
          focusMinutesDone: 25,
        ),
      ];

      expect(computeStreakDays(sessions, now: now), 0);
    });
  });

  group('M7 UI', () {
    testWidgets('HomeScreen displays streak, usage progress, and sessions', (
      tester,
    ) async {
      final session = FocusSession(
        id: 's1',
        subject: 'Physics',
        focusMin: 25,
        breakMin: 5,
        cycles: 1,
        startedAt: DateTime.now(),
        status: FocusSessionStatus.completed,
        focusMinutesDone: 25,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isBlockingOffProvider.overrideWithValue(false),
            dailyStatsProvider.overrideWithValue(
              DailyStatsSummary(
                streakDays: 3,
                todayCompletedCount: 1,
                todayBrokenCount: 0,
                todayFocusMinutesBySubject: const {'Physics': 25},
                recentSessions: [session],
              ),
            ),
            nativeUsageStatsProvider.overrideWith(
              (ref) async => const NativeUsageStats(
                dayKey: '2026-12-03',
                perAppUsageMs: {'com.example.ig': 15 * 60000},
                perAppAttempts: {'com.example.ig': 2},
              ),
            ),
            limitsByPackageProvider.overrideWithValue({
              'com.example.ig': const AppLimit(
                packageName: 'com.example.ig',
                limitMinutes: 30,
              ),
            }),
            installedAppsProvider.overrideWith(
              (ref) async => const [
                InstalledApp(name: 'Instagram', packageName: 'com.example.ig'),
              ],
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 Day Focus Streak'), findsOneWidget);
      expect(find.text('Physics: 25m'), findsOneWidget);
      expect(find.text('Instagram'), findsOneWidget);
      expect(find.text('15m used • 2 blocks'), findsOneWidget);
      expect(find.text('15m left'), findsOneWidget);
      expect(find.text('Limit: 30m'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Physics'), findsOneWidget);
    });

    testWidgets('LimitsScreen shows pending change subtitle', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            limitsStreamProvider.overrideWith(
              (ref) => Stream.value(const [
                AppLimit(
                  packageName: 'com.example.ig',
                  limitMinutes: 20,
                  pendingMinutes: 40,
                  pendingFrom: '2026-12-04',
                ),
              ]),
            ),
            installedAppsProvider.overrideWith(
              (ref) async => const [
                InstalledApp(name: 'Instagram', packageName: 'com.example.ig'),
              ],
            ),
          ],
          child: const MaterialApp(home: LimitsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Pending change, applies tomorrow'),
        findsOneWidget,
      );
    });
  });
}
