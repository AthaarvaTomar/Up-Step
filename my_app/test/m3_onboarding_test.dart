import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/app/home_screen.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/features/onboarding/onboarding_screen.dart';
import 'package:focusmeme/features/onboarding/permissions_provider.dart';
import 'package:focusmeme/native/blocker_channel.dart';
import 'package:focusmeme/native/blocker_models.dart';
import 'package:material_ui/material_ui.dart';

class _FakePermissionChannel extends BlockerChannel {
  _FakePermissionChannel(this._status) : super(isAndroidOverride: true);

  BlockerStatus _status;
  int accessibilityClicks = 0;
  int usageClicks = 0;
  int batteryClicks = 0;
  int autostartClicks = 0;

  void setStatus(BlockerStatus next) {
    _status = next;
  }

  @override
  Future<BlockerStatus> status() async => _status;

  @override
  Future<void> openAccessibility() async {
    accessibilityClicks++;
  }

  @override
  Future<void> openUsageAccess() async {
    usageClicks++;
  }

  @override
  Future<void> openBattery() async {
    batteryClicks++;
  }

  @override
  Future<void> openAutostart() async {
    autostartClicks++;
  }
}

void main() {
  testWidgets('HomeScreen shows MaterialBanner only when accessibility is off', (
    WidgetTester tester,
  ) async {
    final channel = _FakePermissionChannel(
      const BlockerStatus(
        accessibilityEnabled: false,
        usageAccessGranted: true,
        batteryOptimizationIgnored: true,
        serviceRunning: false,
      ),
    );

    final container = ProviderContainer(
      overrides: [blockerChannelProvider.overrideWithValue(channel)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MaterialBanner), findsOneWidget);
    expect(find.textContaining('Blocking is off'), findsOneWidget);

    // Simulate user enabling Accessibility in Settings and returning.
    channel.setStatus(
      const BlockerStatus(
        accessibilityEnabled: true,
        usageAccessGranted: true,
        batteryOptimizationIgnored: true,
        serviceRunning: true,
      ),
    );
    await container.read(permissionStatusProvider.notifier).refresh();
    await tester.pumpAndSettle();

    expect(find.byType(MaterialBanner), findsNothing);
  });

  testWidgets('OnboardingScreen renders all 4 tiles and updates on refresh', (
    WidgetTester tester,
  ) async {
    final channel = _FakePermissionChannel(
      const BlockerStatus(
        accessibilityEnabled: false,
        usageAccessGranted: false,
        batteryOptimizationIgnored: false,
        serviceRunning: false,
      ),
    );

    final container = ProviderContainer(
      overrides: [blockerChannelProvider.overrideWithValue(channel)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: OnboardingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Accessibility Service'), findsOneWidget);
    expect(find.text('Usage Access'), findsOneWidget);
    expect(find.text('Unrestricted Battery'), findsOneWidget);
    expect(
      find.text('OEM Autostart (Xiaomi, Oppo, Vivo, Realme)'),
      findsOneWidget,
    );
    expect(find.text('Enable'), findsNWidgets(3));
    expect(find.text('Open'), findsOneWidget);

    await tester.tap(find.text('Enable').first);
    expect(channel.accessibilityClicks, 1);

    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    expect(channel.autostartClicks, 1);

    // Simulate returning from Settings with Accessibility enabled.
    channel.setStatus(
      const BlockerStatus(
        accessibilityEnabled: true,
        usageAccessGranted: false,
        batteryOptimizationIgnored: false,
        serviceRunning: true,
      ),
    );
    await container.read(permissionStatusProvider.notifier).refresh();
    await tester.pumpAndSettle();

    expect(find.text('Enabled'), findsOneWidget);
    expect(find.text('Enable'), findsNWidgets(2));
  });
}
