import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/app/app.dart';
import 'package:focusmeme/data/app_limit.dart';
import 'package:focusmeme/data/auth_providers.dart';
import 'package:focusmeme/data/focus_session.dart';
import 'package:focusmeme/data/limits_repository.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/features/limits/limits_stream_provider.dart';
import 'package:focusmeme/features/stats/stats_providers.dart';
import 'package:focusmeme/native/blocker_channel.dart';
import 'package:focusmeme/native/installed_app.dart';
import 'package:focusmeme/ui/desktop/desktop_components.dart';
import 'package:focusmeme/ui/mobile/mobile_components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Mobile handheld viewport renders touch NavigationBar & MobileHeroBanner without Desktop sidebar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            blockerChannelProvider.overrideWithValue(
              BlockerChannel(isAndroidOverride: false),
            ),
            installedAppsProvider.overrideWith(
              (ref) async => const <InstalledApp>[],
            ),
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

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(MobileHeroBanner), findsOneWidget);
      expect(find.byType(DesktopWorkspaceHeader), findsNothing);
      expect(find.text('DESKTOP WORKSPACE'), findsNothing);
    },
  );

  testWidgets(
    'Desktop widescreen viewport renders distinct Sidebar, Bento KPIs, Focus Studio, Inline Rule Composer, and Supabase Meme Vault',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = StubLimitsRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authUidProvider.overrideWith((ref) async => 'desktop-uid'),
            blockerChannelProvider.overrideWithValue(
              BlockerChannel(isAndroidOverride: false),
            ),
            limitsRepositoryProvider.overrideWithValue(repo),
            limitsStreamProvider.overrideWith(
              (ref) => repo.watchLimits('desktop-uid'),
            ),
            installedAppsProvider.overrideWith(
              (ref) async => const <InstalledApp>[],
            ),
            sessionsStreamProvider.overrideWith(
              (ref) => Stream.value(const <FocusSession>[]),
            ),
          ],
          child: const FocusMemeApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Desktop uses persistent sidebar + DesktopWorkspaceHeader, NOT mobile NavigationBar.
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('DESKTOP WORKSPACE'), findsOneWidget);
      expect(find.byType(DesktopWorkspaceHeader), findsOneWidget);
      expect(find.byType(DesktopKpiTile), findsNWidgets(4));

      // Navigate to Desktop Focus Studio -> simultaneous dual-parameter deck & timeline.
      await tester.tap(find.text('Focus Studio'));
      await tester.pumpAndSettle();
      expect(find.text('Session Parameters'), findsOneWidget);
      expect(find.text('Planned Window Schedule'), findsOneWidget);

      // Navigate to Desktop App Rules -> persistent inline Rule Composer adds rule without modal dialog.
      await tester.tap(find.text('App Rules'));
      await tester.pumpAndSettle();
      expect(find.text('Enforced Application Matrix'), findsOneWidget);
      expect(find.text('Rule Composer'), findsOneWidget);

      await tester.tap(find.text('Instagram'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2h'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Quota Rule'));
      await tester.pumpAndSettle();
      expect(find.text('2h / day'), findsOneWidget);

      // Navigate to Desktop Meme Vault & Prefs -> Supabase Meme Storage Console & 6 priority sections.
      await tester.tap(find.text('Meme Vault & Prefs'));
      await tester.pumpAndSettle();
      expect(find.text('Supabase Meme Storage Console'), findsOneWidget);
      expect(find.text('memes/uninstall_attempt/'), findsOneWidget);
      expect(find.text('memes/general/'), findsOneWidget);
      expect(find.text('Material UI Appearance'), findsOneWidget);
    },
  );
}
