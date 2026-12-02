import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Settings tab screen (permissions link in M3; meme sync and farewell toggles added in M6).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
        ],
      ),
    );
  }
}
