import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/role_selection_screen.dart';
import 'core/app_theme.dart';
import 'core/no_scroll_behavior.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://otvvuavxksjrmxheifyo.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im90dnZ1YXZ4a3Nqcm14aGVpZnlvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjU1NDk1NjAsImV4cCI6MjA4MTEyNTU2MH0.FuuALMTDV8CfzTU6JWQGdAnGKzFke_4c2O5QVQtDsF8',
  );

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SRM Secure Exam App',
      theme: AppTheme.lightTheme,
      scrollBehavior: NoScrollBehavior(),
      home: const RoleSelectionScreen(),
    );
  }
}
