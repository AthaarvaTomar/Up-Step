import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth_providers.dart';
import '../features/memes/settings_providers.dart';

/// Settings tab screen (permissions link in M3; meme sync and farewell toggles in M6).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<void>>(googleLinkProvider, (previous, next) {
      if (next.hasError && next.error != previous?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google link failed: ${next.error}')),
        );
      }
    });

    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final user = ref.watch(authUserProvider).value;
    final linkState = ref.watch(googleLinkProvider);
    final isLinked = user != null && !user.isAnonymous;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Permissions & setup'),
            subtitle: const Text(
              'Accessibility, Usage Access, Battery, and OEM Autostart',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/onboarding'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(
              isLinked ? 'Google account linked' : 'Link Google account',
            ),
            subtitle: Text(
              isLinked
                  ? (user.email ?? 'Backup active across reinstalls')
                  : 'Save your limits and stats across reinstalls',
            ),
            trailing: isLinked
                ? const Icon(Icons.check_circle)
                : FilledButton(
                    onPressed: linkState.isLoading
                        ? null
                        : () => ref
                              .read(googleLinkProvider.notifier)
                              .linkWithGoogle(),
                    child: Text(linkState.isLoading ? 'Linking...' : 'Link'),
                  ),
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Wi-Fi only meme sync'),
            subtitle: const Text('Download new memes only when on Wi-Fi'),
            value: settings.wifiOnlySync,
            onChanged: notifier.setWifiOnlySync,
          ),
          SwitchListTile(
            title: const Text('Uninstall farewell meme'),
            subtitle: const Text(
              'Play a short meme over the system uninstall dialog',
            ),
            value: settings.farewellMemeOn,
            onChanged: notifier.setFarewellMemeOn,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(
              isLinked ? 'Google account linked' : 'Link Google account',
            ),
            subtitle: Text(
              isLinked
                  ? (user.email ?? 'Backup active across reinstalls')
                  : 'Save your limits and stats across reinstalls',
            ),
            trailing: isLinked
                ? const Icon(Icons.check_circle)
                : FilledButton(
                    onPressed: linkState.isLoading
                        ? null
                        : () => ref
                              .read(googleLinkProvider.notifier)
                              .linkWithGoogle(),
                    child: Text(linkState.isLoading ? 'Linking...' : 'Link'),
                  ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.storage_outlined),
            title: const Text('Meme cache'),
            subtitle: Text(
              '${formatMemeCacheSize(settings.cacheSizeBytes)} / 100 MB'
              '${settings.lastSyncMessage != null ? '\n${settings.lastSyncMessage}' : ''}',
            ),
            trailing: FilledButton(
              onPressed: settings.isSyncing ? null : notifier.syncNow,
              child: Text(settings.isSyncing ? 'Syncing...' : 'Sync now'),
            ),
          ),
        ],
      ),
    );
  }
}
