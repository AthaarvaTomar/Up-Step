import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/app/app.dart';
import 'package:focusmeme/data/app_limit.dart';
import 'package:focusmeme/data/focus_session.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/features/limits/limits_stream_provider.dart';
import 'package:focusmeme/features/stats/stats_providers.dart';
import 'package:focusmeme/native/blocker_channel.dart';
import 'package:focusmeme/native/installed_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Bottom NavigationBar switches across all four tabs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          blockerChannelProvider.overrideWithValue(
            BlockerChannel(isAndroidOverride: false),
          ),
          installedAppsProvider.overrideWith((ref) async => const <InstalledApp>[]),
          limitsStreamProvider.overrideWith(
            (ref) => Stream.value(const <AppLimit>[]),
          ),
          sessionsStreamProvider.overrideWith(
            (ref) => Stream.value(const <FocusSession>[]),
          ),
        ],
        child: const FocusMemeApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Starts on the Home branch.
    expect(find.text('App daily limits'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('Focus'));
    await tester.pumpAndSettle();
    expect(find.text('FOCUS CLOCK'), findsOneWidget);

    await tester.tap(find.text('Limits'));
    await tester.pumpAndSettle();
    expect(find.text('No app limits yet. Tap + to add one.'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Permissions & setup'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('App daily limits'), findsOneWidget);
  });
}
