import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'supabase_options.dart';

Future<void> main() async {
  // Required before calling async platform plugins prior to runApp.
  WidgetsFlutterBinding.ensureInitialized();

  if (SupabaseOptions.isConfigured) {
    await Supabase.initialize(
      url: SupabaseOptions.url,
      publishableKey: SupabaseOptions.anonKey,
    );
  }

  // ProviderScope stores all Riverpod provider states for the widget tree below it.
  runApp(const ProviderScope(child: FocusMemeApp()));
}
