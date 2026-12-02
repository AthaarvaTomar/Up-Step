import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/limits/limits_providers.dart';
import '../features/onboarding/permissions_provider.dart';

/// Home tab screen (usage stats and streak added in M7;
/// "Blocking is off" `MaterialBanner` added in M3).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBlockingOff = ref.watch(isBlockingOffProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: Column(
        children: [
          if (isBlockingOff)
            MaterialBanner(
              leading: const Icon(Icons.warning_amber_rounded),
              content: const Text(
                'Blocking is off. Enable Accessibility so FocusMeme can block apps.',
              ),
              actions: [
                TextButton(
                  onPressed: () => context.push('/onboarding'),
                  child: const Text('Setup'),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(blockerChannelProvider).openAccessibility(),
                  child: const Text('Enable'),
                ),
              ],
            ),
          const Expanded(child: Center(child: Text('Home tab'))),
        ],
      ),
    );
  }
}
